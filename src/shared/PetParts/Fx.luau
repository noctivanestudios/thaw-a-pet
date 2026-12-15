--!strict
-- One handler per recipe fx id (Config/Pets.luau `fx`). Each makes the species' extra feature
-- visible at phone size, built from blocks and wedges like the rest of the pet (owner 2026-12-04:
-- cubes and rectangles, not ovals or balls). Stages: `pre` sets build flags before the plan runs
-- (eye style, no default wings), `shape` runs after the plan and before the eyes (face patches, eye
-- positions), `post` runs last and adds parts on the finished anatomy.

local Kit = require(script.Parent.Kit)
local Features = require(script.Parent.Features)

type Ctx = Kit.Ctx
type Anatomy = Kit.Anatomy
type Paint = Kit.Paint

export type Handler = Kit.FxHandler

local V, T, R = Kit.V, Kit.T, Kit.R
local C = Kit.C
local box, seg, plate, pair = Kit.box, Kit.seg, Kit.plate, Kit.pair

local Fx = {}
local H: { [string]: Handler } = {}
Fx.HANDLERS = H

-- side of the stone rim round a chest core (chest_core; rock_lumps runs its cracks from its corners)
local CHEST_RIM = 0.9

-- helpers ---------------------------------------------------------------------------------------

local function hk(A: Anatomy): number
	return math.min(A.headSize.X, A.headSize.Y) / 1.2
end

local function bk(A: Anatomy): number
	return math.clamp((A.bodySize.X + A.bodySize.Z) / 4.1, 0.45, 1.6)
end

local function colorOf(ctx: Ctx, paint: Paint): Color3
	if typeof(paint) == "Color3" then
		return paint :: Color3
	end
	return ctx.pal[paint :: string]
end

-- the candidate that stands out most against the body colour
local function contrast(ctx: Ctx, cands: { Paint }): Paint
	local base = Kit.lum(ctx.pal.b)
	local best, bestD = cands[1], -1
	for _, c in cands do
		local d = math.abs(Kit.lum(colorOf(ctx, c)) - base)
		if d > bestD then
			best, bestD = c, d
		end
	end
	return best
end

local function spots(
	ctx: Ctx,
	name: string,
	paint: Paint,
	cf: CFrame,
	size: Vector3,
	dirs: { Vector3 },
	w: number,
	finish: string?
)
	-- the centre line and one side (Kit.sides builds the mirror twins)
	Kit.sides(dirs, function(d: Vector3, _s: number, k: number)
		local f = 1 - (k % 3) * 0.14
		Kit.patch(ctx, name, paint, cf, size, d, w * f, nil, finish)
	end)
end

-- a gem standing on a face: a square prism turned 45 degrees about the face normal
local function crystal(
	ctx: Ctx,
	name: string,
	paint: Paint,
	cf: CFrame,
	size: Vector3,
	dir: Vector3,
	h: number,
	w: number,
	finish: string?
)
	-- leaning out to its side (none on the centre line, so a centred gem stays symmetric)
	local roll = if dir.X > 1e-6 then -10 elseif dir.X < -1e-6 then 10 else 0
	local at = Kit.onSurf(cf, size, dir, h * 0.25) * CFrame.new(0, h * 0.5, 0) * R(8, 45, roll)
	box(ctx, name, paint, at, Vector3.new(w, h, w), finish)
end

-- a flat four-point star sparkle lying on a face (a square turned 45 degrees)
local function sparkle(
	ctx: Ctx,
	name: string,
	paint: Paint,
	cf: CFrame,
	size: Vector3,
	dir: Vector3,
	d: number,
	finish: string?
)
	local at = Kit.onSurf(cf, size, dir, d * 0.05) * R(0, 45, 0)
	box(ctx, name, paint, at, Vector3.new(d, 0.12, d), finish)
end

-- a flat panel on the face of a mass that `dir` points at, `m` of the face's width and height
local function panel(
	ctx: Ctx,
	name: string,
	paint: Paint,
	cf: CFrame,
	size: Vector3,
	dir: Vector3,
	m: number,
	mz: number?
): BasePart
	local _, _, _, hx, hz = Kit.face(cf, size, dir)
	return Kit.patch(ctx, name, paint, cf, size, dir, 2 * hx * m, 2 * hz * (mz or m))
end

local function withAxis(v: Vector3, i: number, value: number): Vector3
	return if i == 1
		then Vector3.new(value, v.Y, v.Z)
		elseif i == 2 then Vector3.new(v.X, value, v.Z)
		else Vector3.new(v.X, v.Y, value)
end

-- A band wrapping a stepped mass (cf, size) like a ribbon, `g` proud of it and following its steps:
-- `along` is the band's thin axis (1: a stripe from front to back over the top; 3: a ring around
-- the middle), `off` its offset along that axis and `t` its width. Two boxes.
local function band(
	ctx: Ctx,
	name: string,
	paint: Paint,
	cf: CFrame,
	size: Vector3,
	along: number,
	off: number,
	t: number,
	g: number,
	finish: string?,
	bevel: number?
)
	local slab, core = Kit.steps(size, Kit.stepOf(size, bevel))
	local at = cf * CFrame.new(withAxis(Vector3.zero, along, off))
	local grow = Vector3.one * (2 * math.max(g, Kit.STEP))
	box(ctx, name, paint, at, withAxis(slab + grow, along, t), finish)
	if core then
		box(ctx, name, paint, at, withAxis(core + grow, along, t * 0.98), finish)
	end
end

local function lift(ctx: Ctx, amount: number)
	ctx.flags.eyeLift = math.max(tonumber(ctx.flags.eyeLift) or 0, amount)
end

local function headPoint(A: Anatomy, x: number, y: number, f: number): Vector3
	return Kit.surf(A.head, A.headSize, V(x, y, f))
end

-- the real parts a neck band wraps (Kit.collar sizes the band to the widest one around the neck)
local function neckShells(ctx: Ctx): { Kit.Shell }
	return Kit.shells(ctx, { "Head", "Body", "Neck" })
end

-- head-relative offset (x right, y up, f forwards) scaled by the head size
local function hoff(A: Anatomy, x: number, y: number, f: number): Vector3
	local k = hk(A)
	return (A.head.RightVector * x + A.head.UpVector * y + A.head.LookVector * f) * k
end

-- the eye height and eye frames the plan will use (for face patches drawn before the eyes)
local eyePlan = Features.eyePlan

local function antlers(ctx: Ctx, A: Anatomy, paints: { Paint }, finish: string?, scale: number)
	local k = hk(A) * scale
	pair(function(s: number)
		local base = headPoint(A, s * 0.35, 1, -0.15)
		local mid = base + V(s * 0.35, 0.55, -0.05) * k
		local top = base + V(s * 0.6, 1.3, -0.18) * k
		seg(ctx, "Antler", paints[1], base - V(0, 0.08, 0) * k, mid, 0.17 * k, finish)
		seg(ctx, "Antler", paints[2], mid, top, 0.15 * k, finish)
		-- Both forks start on the beam centreline. The brow tine opens inwards so it
		-- reads separately from the upright beam from the front as well as the side.
		local t1 = mid:Lerp(top, 0.12)
		seg(ctx, "AntlerTine", paints[3], t1, t1 + V(-s * 0.16, 0.45, 0.3) * k, 0.13 * k, finish)
		local t2 = mid:Lerp(top, 0.62)
		seg(ctx, "AntlerTine", paints[1], t2, t2 + V(s * 0.45, 0.38, 0.06) * k, 0.12 * k, finish)
	end)
end

-- body-surface sample directions: the centre line and the left side, each side entry mirrored by
-- Kit.sides (owner 2026-12-04: markings are symmetric); spot counts along the list: 2, 3, 5, 6, 8
local BACK = {
	V(-0.38, 0.95, 0.12),
	V(0, 1, -0.3),
	V(-0.6, 0.7, -0.4),
	V(0, 1, 0.45),
	V(-0.55, 0.75, 0.45),
}

-- body-plan-independent spread of at most n spots over the torso (and segments for serpents)
local function bodyDirs(n: number): { Vector3 }
	local out, count = {}, 0
	for _, d in BACK do
		local cost = if math.abs(d.X) < 1e-6 then 1 else 2
		if count + cost > n then
			break
		end
		table.insert(out, d)
		count += cost
	end
	return out
end

-- the joints on the centre line and the left side (Kit.sides mirrors them)
local function leftJoints(A: Anatomy): { Vector3 }
	local out = {}
	for _, j in A.joints do
		if j.X <= 1e-6 then
			table.insert(out, j)
		end
	end
	return out
end

-- runs fn on each eye frame, the two eyes of a face as a mirrored pair (Kit.pair): patches and
-- turrets around the eyes come out as mirror images
local function eachEye(frames: { CFrame }, fn: (cf: CFrame) -> ())
	if #frames == 2 then
		local left, right = frames[1], frames[2]
		if left.Position.X > right.Position.X then
			left, right = right, left
		end
		pair(function(s: number)
			fn(if s < 0 then left else right)
		end)
	else
		for _, cf in frames do
			fn(cf)
		end
	end
end

-- flags only --------------------------------------------------------------------------------------

H.eye_stalks = {
	pre = function(ctx: Ctx)
		ctx.flags.eyeStalk = 0.75
	end,
}

H.glow_eyes = {
	pre = function(ctx: Ctx)
		ctx.flags.eyeStyle = "glow"
	end,
}

H.no_eyes = {
	pre = function(ctx: Ctx)
		ctx.flags.eyeStyle = "blind"
		-- the mouth in the closed eyes' deep rose, so the face reads at phone size (Codex pet review
		-- 2026-12-10: pale pink lips on a pale pink face)
		ctx.flags.lips = Features.BLIND_EYE
	end,
}

-- head and face -----------------------------------------------------------------------------------

H.antennae = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = hk(A)
		pair(function(s: number)
			local base = headPoint(A, s * 0.3, 1, 0.3)
			local tip = base + V(s * 0.5, 0.9, 0.4) * k
			seg(ctx, "Antenna", "a", base - V(0, 0.06, 0), tip, 0.1 * k)
			box(ctx, "AntennaTip", "s", CFrame.new(tip) * A.head.Rotation, Vector3.new(0.28, 0.28, 0.28) * k)
		end)
	end,
}

H.antlers_big = {
	post = function(ctx: Ctx, A: Anatomy)
		antlers(ctx, A, { "a", "a", "a" }, nil, 1.05)
	end,
}

H.aurora_antlers = {
	post = function(ctx: Ctx, A: Anatomy)
		antlers(ctx, A, { C.auroraG, C.auroraC, C.auroraV }, "neon", 1.15)
	end,
}

H.barbels = {
	post = function(ctx: Ctx, A: Anatomy)
		-- short whiskers swept forwards from the lips; long downward ones read as legs the pet
		-- stands on. A virtual head (fish) roots them on the real body surface.
		local k = hk(A) * 1.3
		local shells = Kit.shells(ctx, { "Head", "Body", "Belly" })
		pair(function(s: number)
			local root = headPoint(A, s * 0.45, -0.35, 0.9)
			local p = Kit.exit(shells, A.head.Position, root - A.head.Position)
			if p then
				root = p - (p - A.head.Position).Unit * (0.05 * k)
			end
			local pts = { root, root + V(s * 0.12, -0.06, 0.2) * k, root + V(s * 0.22, -0.14, 0.34) * k }
			Kit.chain(ctx, "Barbel", "a", pts, 0.12 * k, 0.09 * k)
		end)
	end,
}

H.blue_face = {
	shape = function(ctx: Ctx, A: Anatomy)
		panel(ctx, "FaceMask", C.blueFace, A.head, A.headSize, V(0, -0.05, 1), 0.82, 0.86)
		lift(ctx, 0.05)
		ctx.flags.eyeBg = C.blueFace
	end,
	post = function(ctx: Ctx, A: Anatomy)
		-- a snub-nosed monkey's small upturned nose under the eyes (likeness re-check 2026-12-04: the
		-- snub nose was missing), a shade darker than the face, standing on the mask
		local k = hk(A)
		local d = A.eyes[1] and A.eyes[1].d or 0.4 * k
		local eyeY = if A.eyes[1] then A.head:PointToObjectSpace(A.eyes[1].cf.Position).Y else 0
		local y = eyeY - d * 0.5 - 0.2 * k
		local front = A.head * CFrame.new(0, y, -A.headSize.Z / 2)
		box(ctx, "SnubNose", C.blueFace:Lerp(C.dark, 0.3), front * T(0, 0, 0.06 * k), Vector3.new(0.38, 0.2, 0.2) * k)
	end,
}

H.buck_teeth = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = hk(A)
		if ctx.speciesId == "dambuilder" then
			-- Separate incisors hanging below the lip, clear of the dark nose.
			pair(function(s: number)
				local c = CFrame.new(A.nose) * A.head.Rotation * T(s * 0.125 * k, -0.35 * k, 0.025 * k)
				box(ctx, "Tooth", C.white, c, Vector3.new(0.21, 0.39, 0.15) * k)
			end)
			return
		end
		local base = A.nose - A.head.UpVector * 0.34 * k - A.head.LookVector * 0.04 * k
		pair(function(s: number)
			local c = base + A.head.RightVector * s * 0.08 * k
			box(ctx, "Tooth", C.white, CFrame.new(c) * A.head.Rotation, Vector3.new(0.14, 0.24, 0.1) * k)
		end)
	end,
}

H.cheek_pouches = {
	-- a pocket gopher's small eyes (blind re-check 2, 2026-12-04: big eyes and ears read as a
	-- hamster)
	shape = function(_ctx: Ctx, A: Anatomy)
		A.eyeScale *= 0.72
	end,
	post = function(ctx: Ctx, A: Anatomy)
		local k = hk(A)
		pair(function(s: number)
			-- stuffed pouches bulging low on each side of the face beside the muzzle, half sunk into
			-- the head and stepped like the head, in a shade between the coat and the light fur
			-- (blind re-check 2, 2026-12-04: one long box from the cheek back over the shoulder read
			-- as a board pasted on the body side)
			local c = headPoint(A, s, -0.5, 0.62)
				+ (A.head.LookVector * 0.16 - A.head.UpVector * 0.12 - A.head.RightVector * s * 0.08) * k
			local paint = ctx.pal.b:Lerp(ctx.pal.s, 0.68)
			Kit.mass(ctx, "CheekPouch", paint, CFrame.new(c) * A.head.Rotation, Vector3.new(0.6, 0.72, 0.74) * k)
		end)
	end,
}

H.cheek_ruff = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = hk(A)
		pair(function(s: number)
			Kit.spike(ctx, "Ruff", "s", A.head, A.headSize, V(s, -0.3, 0.2), 0.55 * k, 0.32 * k, V(s * 0.3, -0.7, -0.2))
			Kit.spike(
				ctx,
				"Ruff",
				"s",
				A.head,
				A.headSize,
				V(s, 0.05, -0.05),
				0.45 * k,
				0.28 * k,
				V(s * 0.2, -0.2, -0.5)
			)
		end)
	end,
}

H.cone_eyes = {
	shape = function(ctx: Ctx, A: Anatomy)
		local k = hk(A)
		local _, frames = eyePlan(ctx, A)
		local moved = {}
		eachEye(frames, function(cf: CFrame)
			box(ctx, "EyeTurret", "b", cf * CFrame.new(0, 0, -0.16 * k), Vector3.new(0.62, 0.62, 0.72) * k)
		end)
		for _, cf in frames do
			table.insert(moved, cf * CFrame.new(0, 0, -0.52 * k))
		end
		A.eyeMode = "fixed"
		A.eyePos = moved
		A.eyeScale *= 0.75
	end,
}

H.crown_crest = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = hk(A)
		-- the middle point swept back into a basilisk's head crest (likeness review 2026-12-04: three
		-- upright spikes read as a crown of spines), the side points fanned out over the cheeks
		Kit.spike(ctx, "Crown", "a", A.head, A.headSize, V(0, 1, -0.3), 0.95 * k, 0.4 * k, V(0, -0.2, -1.1))
		pair(function(s: number)
			Kit.spike(
				ctx,
				"Crown",
				"a",
				A.head,
				A.headSize,
				V(s * 0.82, 0.8, -0.04),
				0.74 * k,
				0.21 * k,
				V(s * 1.2, -0.39, -0.31)
			)
		end)
	end,
}

H.crown_fins = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = hk(A) * 1.2
		Kit.spike(ctx, "Coral", "a", A.head, A.headSize, V(0, 1, -0.25), 0.6 * k, 0.2 * k, V(0, 0, -0.3))
		local top = Kit.surf(A.head, A.headSize, V(0, 1, -0.25))
		pair(function(s: number)
			Kit.spike(
				ctx,
				"Coral",
				"a",
				A.head,
				A.headSize,
				V(s * 0.4, 0.9, 0.08),
				0.48 * k,
				0.18 * k,
				V(s * 0.3, 0, 0)
			)
			seg(ctx, "Coral", "a", top - V(0, 0.05, 0), top + V(s * 0.28, 0.42, 0.05) * k, 0.14 * k)
		end)
	end,
}

H.dewlap = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = hk(A)
		local root = headPoint(A, 0, -1, 0.1) + A.head.UpVector * 0.1 * k
		seg(ctx, "Dewlap", "s", root, root - Vector3.new(0, 0.75 * k, 0) - A.head.LookVector * 0.1 * k, 0.36 * k)
	end,
}

H.ear_tips = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = hk(A)
		for _, tip in A.earTips do
			box(ctx, "EarTip", "a", CFrame.new(tip) * A.head.Rotation, Vector3.new(0.34, 0.36, 0.24) * k)
		end
	end,
}

-- An owl's brow over its eyes: a ridge a side from over the beak out over the outer corner of the
-- eye, rising outwards so the two make a shallow V. Each is a Wedge with its tall back sunk into the
-- face and its top sloping down to a front edge `out` studs before the face, its flat underside
-- just over the eye frame, so the eyes sit in under it (blind re-check 3, 2026-12-05: eye rings
-- standing out of a flat face read as goggles). Returns the two brows.
local function owlBrow(ctx: Ctx, A: Anatomy, paint: Paint, out: number, tilt: number): { BasePart }
	local d, frames = eyePlan(ctx, A)
	local S = A.headSize
	local c = Kit.stepOf(S)
	-- the eye's top edge (with its frame when it has one), the top of the face (the head's top step)
	local top = (if ctx.flags.eyeRim then 0.62 else 0.5) * d
	local faceTop = S.Y / 2 - c
	local made = {}
	eachEye(frames, function(cf: CFrame)
		local local0 = A.head:PointToObjectSpace(cf.Position)
		local s = if local0.X < 0 then -1 else 1
		-- from the middle of the face to past the eye's outer edge; the foot just over the eye, never
		-- over the face's top step (it would stand off the step with a slit under it); the back sunk
		-- through the step into the head's core
		-- turned about its inner foot, so it rises outwards and never dips over the eye; its inner
		-- end short of the middle, so the two brows never overlap
		local inner = 0.03
		local outer = math.abs(local0.X) + Features.EYE_W * d * 0.5 + 0.2 * d
		local h = 0.34 * d
		local depth = out + c + 0.05
		local foot = math.min(local0.Y + top + 0.06 * d, faceTop - 0.02)
		local at = A.head
			* CFrame.new(s * inner, foot, -S.Z / 2 - out + depth / 2)
			* R(0, 0, s * tilt)
			* CFrame.new(s * (outer - inner) / 2, h / 2, 0)
		table.insert(made, Kit.wedge(ctx, "Brow", paint, at, Vector3.new(outer - inner, h, depth)))
	end)
	return made
end

H.eclipse_ring = {
	shape = function(ctx: Ctx, _A: Anatomy)
		-- the eclipse in the owl's eyes: a glowing gold ring round each dark eye, like the sun's
		-- corona round the moon (likeness re-check 2026-12-04: a ring standing behind the head read
		-- from the side as a loose bar stuck to the head); a narrower ring set in under a brow (blind
		-- re-check 3, 2026-12-05: wide rings standing out of a flat face read as goggles): a thin
		-- ring, the eye's own frame
		ctx.flags.eyeRim = ctx.pal.a
		ctx.flags.eyeRimFinish = "neon"
		ctx.flags.eyeRimGrow = 0.16
	end,
}

-- A barn owl's heart-shaped face (blind re-check 3, 2026-12-05: a seraph owl with its eyes on a plain
-- box head read as a phoenix chick or a dove): a broad pale disc over the face under a shallow V of
-- golden-tan brows, the top of the heart, so the face reads dished with the eyes and bill set in it
-- (round 4 renders: a ruff framing each eye read as goggles, then as glasses).
H.heart_face = {
	shape = function(ctx: Ctx, A: Anatomy)
		local k = hk(A)
		local ruff: Paint = ctx.pal.b:Lerp(ctx.pal.a, 0.55)
		panel(ctx, "FaceDisc", "s", A.head, A.headSize, -Vector3.zAxis, 0.9, 0.92)
		lift(ctx, 0.05)
		owlBrow(ctx, A, ruff, 0.1 * k, 10)
	end,
}

H.eye_patch_white = {
	shape = function(ctx: Ctx, A: Anatomy)
		pair(function(s: number)
			-- the orca marking: a white panel on the flank behind and above the eye, well clear of
			-- the eye on the front face (it must not read as a second pair of eyes)
			Kit.patch(ctx, "EyePatch", "s", A.body, A.bodySize, V(s, 0.42, 0.8), 0.8, 0.42)
		end)
		A.eyeScale *= 1.15
	end,
}

H.eye_patches = {
	shape = function(ctx: Ctx, A: Anatomy)
		local d, frames = eyePlan(ctx, A)
		eachEye(frames, function(cf: CFrame)
			box(ctx, "EyePatch", "a", cf * CFrame.new(0, -0.08 * d, 0), Vector3.new(1.28 * d, 1.5 * d, 0.08))
		end)
		lift(ctx, 0.05)
		ctx.flags.eyeBg = ctx.pal.a
	end,
}

H.face_disc = {
	shape = function(ctx: Ctx, A: Anatomy)
		local d, frames = eyePlan(ctx, A)
		if ctx.speciesId == "eclipse_owlbear" then
			-- Pale feathers meet above the bill, framing the two gold eclipse rings.
			local plumage = ctx.pal.s:Lerp(Kit.C.white, 0.32)
			eachEye(frames, function(cf: CFrame)
				local side = math.sign(cf.Position.X)
				box(
					ctx,
					"FaceDisc",
					plumage,
					cf * T(side * 0.04 * d, -0.09 * d, 0) * R(0, 0, -side * 17),
					Vector3.new(1.61 * d, 1.92 * d, 0.08)
				)
			end)
			lift(ctx, 0.05)
			ctx.flags.eyeBg = plumage
			return
		end
		-- the two plates meet in the middle: built as a mirrored pair, so neither is nudged apart
		-- from the other (owner report 2026-12-04: the left plate sat lower than the right)
		eachEye(frames, function(cf: CFrame)
			box(ctx, "FaceDisc", "s", cf, Vector3.new(1.75 * d, 1.75 * d, 0.08))
		end)
		lift(ctx, 0.05)
		ctx.flags.eyeBg = ctx.pal.s
	end,
}

H.face_stripe = {
	shape = function(ctx: Ctx, A: Anatomy)
		band(ctx, "FaceStripe", "s", A.head, A.headSize, 1, 0, 0.26 * A.headSize.X, 0.03)
	end,
}

H.fangs = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = hk(A)
		pair(function(s: number)
			local c = A.nose
				- A.head.UpVector * 0.3 * k
				+ A.head.RightVector * s * 0.13 * k
				- A.head.LookVector * 0.08 * k
			-- a white fang pointing down: a wedge whose point hangs under the lip
			Kit.wedge(
				ctx,
				"Fang",
				C.white,
				CFrame.new(c) * A.head.Rotation * R(90, 0, 0),
				Vector3.new(0.12, 0.1, 0.28) * k
			)
		end)
	end,
}

H.feather_antennae = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = hk(A)
		pair(function(s: number)
			local base = headPoint(A, s * 0.3, 1, 0.3)
			local top = base + V(s * 0.35, 0.7, 0.3) * k
			if ctx.p.plumes then
				-- `plumes`: a broad feathery frond on a long stalk (likeness review 2026-12-04: a
				-- square vane on the tip read as a butterfly's club; blind re-check 2: a wedge
				-- tapering to a point read as a horn, a square plate on a rod as a flag). A square
				-- turned on its corner, the stalk running through two opposite corners and on past
				-- it, so the outline is a leaf with a midrib: narrow at the root, widest in the middle,
				-- pointed at the tip. It stands just behind the stalk, turned half towards the front
				-- so it reads wide from the front and from the side.
				local tip = top + V(s * 0.16, 0.66, 0.14) * k
				seg(ctx, "Antenna", "a", base - V(0, 0.06, 0), tip, 0.09 * k)
				local n = V(s * 0.6, 0, 0.8).Unit
				local up = (tip - base).Unit
				local z = (n - up * n:Dot(up)).Unit
				local centre = base:Lerp(tip, 0.6) - z * 0.06 * k
				local cf = CFrame.fromMatrix(centre, up:Cross(z), up, z) * CFrame.Angles(0, 0, math.rad(45))
				local paint = ctx.pal.a:Lerp(Color3.new(1, 1, 1), 0.3)
				box(ctx, "Feather", paint, cf, Vector3.new(0.5 * k, 0.5 * k, 0.08 * k))
				return
			end
			seg(ctx, "Antenna", "a", base - V(0, 0.06, 0), top, 0.09 * k)
			-- the vane stands a little in front of the antenna, so their faces never cross flat
			local ahead = V(0, 0, 0.07) * k
			-- stalk coloured and narrow (a vane in the wing colour read as a second pair of wings)
			plate(
				ctx,
				"Feather",
				ctx.pal.a:Lerp(ctx.pal.s, 0.25),
				top - V(s * 0.1, 0.25, 0.1) * k + ahead,
				top + V(s * 0.3, 0.7, 0.2) * k + ahead,
				V(0, 0, 1),
				0.36 * k,
				0.08 * k
			)
		end)
	end,
}

H.flame_crest = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = hk(A)
		Kit.spike(ctx, "Flame", C.flameO, A.head, A.headSize, V(0, 1, 0.2), 0.8 * k, 0.34 * k, V(0, 0, -0.35), "neon")
		pair(function(s: number)
			Kit.spike(
				ctx,
				"Flame",
				C.flameY,
				A.head,
				A.headSize,
				V(s * 0.25, 1, -0.12),
				0.55 * k,
				0.28 * k,
				V(s * 0.1, 0, -0.4),
				"neon"
			)
		end)
	end,
}

H.flame_tips = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = hk(A)
		for _, tip in A.earTips do
			box(
				ctx,
				"EarFlame",
				C.flameO,
				CFrame.new(tip + Vector3.new(0, 0.16 * k, 0)) * A.head.Rotation,
				Vector3.new(0.36, 0.56, 0.32) * k,
				"neon"
			)
			box(
				ctx,
				"EarFlame",
				C.flameY,
				CFrame.new(tip + Vector3.new(0, 0.46 * k, 0)) * A.head.Rotation,
				Vector3.new(0.22, 0.3, 0.2) * k,
				"neon"
			)
		end
	end,
}

H.forehead_mark = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = hk(A)
		local S = A.headSize
		local face = A.head * CFrame.new(0, 0, -S.Z / 2)
		local yTop = S.Y / 2 - Kit.stepOf(S)
		local at = face * CFrame.new(0, yTop - 0.24 * k, 0) * R(0, 0, 45)
		box(ctx, "ForeheadMark", "a", at, Vector3.new(0.3, 0.3, 0.08) * k + Vector3.new(0, 0, 0.02), "neon")
		pair(function(s: number)
			local dot = face * CFrame.new(s * 0.3 * k, yTop - 0.52 * k, 0)
			box(ctx, "ForeheadDot", "a", dot, Vector3.new(0.13, 0.13, 0.08) * k + Vector3.new(0, 0, 0.02), "neon")
		end)
	end,
}

H.front_tusk = {
	post = function(ctx: Ctx, A: Anatomy)
		local L = A.bodySize.Z
		local base = headPoint(A, 0, 0.05, 1)
		local dir = (A.head.LookVector + A.head.UpVector * 0.18).Unit
		local tip = base + dir * L * 0.8
		-- the root sits deep in the head; the tusk narrows in two steps to its tip, and two rings
		-- stand proud in a darker ivory so the spiral reads
		seg(ctx, "Tusk", "a", base - dir * 0.25, tip - dir * 0.4, 0.2)
		seg(ctx, "TuskTip", "a", tip - dir * 0.46, tip - dir * 0.06, 0.13)
		local ring = colorOf(ctx, "a"):Lerp(Color3.fromHex("#7A6A48"), 0.3)
		for _, t in { 0.3, 0.6 } do
			local c = base:Lerp(tip, t)
			box(ctx, "TuskRing", ring, Kit.alongY(c, dir), Vector3.new(0.27 - t * 0.05, 0.07, 0.27 - t * 0.05))
		end
	end,
}

H.gills = {
	post = function(ctx: Ctx, A: Anatomy)
		-- `gillScale`: smaller tufts (an olm's; likeness re-check 2026-12-04: big fronds read as an
		-- axolotl's)
		local k = hk(A) * (tonumber(ctx.p.gillScale) or 1)
		pair(function(s: number)
			for i, y in { 0.45, 0.05, -0.35 } do
				local len = (0.72 - i * 0.07) * k
				-- "solid": the far gills sit behind the head in the card view; see-through, they were
				-- drawn across the crystal face (Codex pet review 2026-12-10)
				Kit.spike(
					ctx,
					"Gill",
					"a",
					A.head,
					A.headSize,
					V(s, y, -0.3),
					len,
					0.22 * k,
					V(s * 0.2, y * 0.6, -0.6),
					"solid"
				)
			end
		end)
	end,
}

H.gills_crown = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = hk(A)
		local tips = {}
		pair(function(s: number)
			for i, y in { 0.75, 0.35, -0.05 } do
				local len = (0.85 - i * 0.08) * k
				local g = Kit.spike(
					ctx,
					"Gill",
					"a",
					A.head,
					A.headSize,
					V(s, y, -0.3),
					len,
					0.24 * k,
					V(s * 0.1, 0.8, -0.4),
					"neon"
				)
				if i == 1 then
					-- the wedge's back top corner is the point of the gill
					table.insert(tips, g.CFrame * Vector3.new(0, g.Size.Y * 0.42, g.Size.Z * 0.3))
				end
			end
		end)
		-- the crown star sits on the crown of the head
		local crownTop = headPoint(A, 0, 1, -0.1) + A.head.UpVector * 0.08 * k
		table.insert(tips, crownTop)
		for _, p in tips do
			box(ctx, "GillStar", C.star, CFrame.new(p) * R(45, 0, 45), Vector3.new(0.24, 0.24, 0.24) * k, "neon")
		end
	end,
}

H.grumpy_brow = {
	post = function(ctx: Ctx, A: Anatomy)
		for i, eye in A.eyes do
			local s = if i % 2 == 1 then -1 else 1
			local d = eye.d
			box(
				ctx,
				"Brow",
				"a",
				eye.cf * CFrame.new(0, 0.7 * d, -0.06) * CFrame.Angles(0, 0, math.rad(s * 20)),
				Vector3.new(1.0 * d, 0.24 * d, 0.16)
			)
		end
	end,
}

H.halo = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = hk(A)
		-- set back and up so the front bar clears the horn with a visible gap (Codex pet review
		-- 2026-12-10: at (0, 1, -0.1) and 0.5 up the unicorn's horn ran through the front bar)
		local gap = 0.6
		local c = Kit.surf(A.head, A.headSize, V(0, 1, -0.4)) + Vector3.new(0, gap * k, 0)
		local frame = CFrame.new(c) * A.head.Rotation * R(-14, 0, 0)
		local r = 0.58 * k
		local long = r * 2 + 0.12 * k
		-- a square halo of four bars: the side bars a mirrored pair, the front and back bars across
		-- the middle (owner 2026-12-04: built one by one they came out uneven)
		pair(function(s: number)
			Kit.detached(
				box(ctx, "Halo", C.gold, frame * CFrame.new(s * r, 0, 0), Vector3.new(0.12 * k, 0.1 * k, long), "neon")
			)
		end)
		for _, z in { -r, r } do
			Kit.detached(
				box(ctx, "Halo", C.gold, frame * CFrame.new(0, 0, z), Vector3.new(long, 0.1 * k, 0.12 * k), "neon")
			)
		end
	end,
}

H.hammer_head = {
	shape = function(ctx: Ctx, A: Anatomy)
		local S = A.headSize
		local hammer = A.head * T(0, 0.08 * S.Y, 0.28 * S.Z)
		-- a wide bar across the front of the face; the eyes sit on its front face near the tips
		local w = S.X * 2.2
		local size = Vector3.new(w, S.Y * 0.62, S.Z * 0.62)
		box(ctx, "Hammer", "b", hammer, size)
		local d = 1.3 * 0.32 * math.min(S.X, S.Y)
		local eyes = {}
		pair(function(s: number)
			local x = w / 2 - Features.EYE_W * d * 0.5 - 0.14
			table.insert(eyes, hammer * CFrame.new(s * x, 0.02, -size.Z / 2))
		end)
		A.eyeMode = "fixed"
		A.eyePos = eyes
		A.eyeScale = 1.3
	end,
}

H.head_casque = {
	post = function(ctx: Ctx, A: Anatomy)
		local S = A.headSize
		box(
			ctx,
			"Casque",
			"s",
			A.head * T(0, 0.48 * S.Y, -0.26 * S.Z) * R(-25, 0, 0),
			Vector3.new(0.24 * S.X, S.Y * 0.9, S.Z * 0.7)
		)
	end,
}

H.head_fins = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = hk(A) * 1.2
		-- a plan without a Head part (the ray) has a virtual head: root each fin just inside the real
		-- body surface under it, or the fins float in front of the body
		local shells = if ctx.model:FindFirstChild("Head") == nil then Kit.shells(ctx, { "Body", "Belly" }) else nil
		pair(function(s: number)
			-- rooted low on the head, so the curl stays under the eye frames (Codex blind eye review
			-- 2026-12-10: -0.5 before the frames moved down to stay even)
			local root = headPoint(A, s * 0.95, -0.62, 0.75)
			if shells then
				local from = A.body.Position
				local p = Kit.exit(shells, from, root - from)
				if p then
					root = p - (p - from).Unit * 0.1
				end
			end
			-- they curl forwards and outwards, clear of the eyes
			local pts = { root, root + V(s * 0.3, -0.12, 0.5) * k, root + V(s * 0.38, 0.28, 0.7) * k }
			Kit.chain(ctx, "HeadFin", "b", pts, 0.26 * k, 0.2 * k)
		end)
	end,
}

H.headdress = {
	-- the band comes down to 0.2 of the head height above its middle; the eyes stay under it
	pre = function(ctx: Ctx)
		ctx.flags.hatLine = 0.2
	end,
	post = function(ctx: Ctx, A: Anatomy)
		local S = A.headSize
		local capCf = A.head * T(0, 0.4 * S.Y, -0.04 * S.Z)
		-- "solid": cloth is never see-through, and the far lappet see-through was drawn across the
		-- crystal sphinx's face in the card view (Codex pet review 2026-12-10)
		box(ctx, "Headdress", "a", capCf, Vector3.new(S.X * 1.1, S.Y * 0.32, S.Z * 1.1), "solid")
		box(
			ctx,
			"HeaddressBand",
			C.gold,
			capCf * T(0, -0.16 * S.Y, 0),
			Vector3.new(S.X * 1.14, 0.08 * S.Y, S.Z * 1.14),
			"shiny"
		)
		pair(function(s: number)
			local top = A.head * V(s * 0.52 * S.X, 0.14 * S.Y, -0.05 * S.Z)
			local bottom = top - Vector3.new(0, 0.95 * S.Y, 0) + A.head.LookVector * 0.08
			plate(ctx, "Lappet", "a", top, bottom, Vector3.new(s, 0, 0), 0.4 * S.X, 0.12, "solid")
			plate(
				ctx,
				"LappetStripe",
				C.gold,
				top:Lerp(bottom, 0.55) + V(s * 0.08, 0, 0),
				bottom + V(s * 0.08, 0.05, 0),
				Vector3.new(s, 0, 0),
				0.41 * S.X,
				0.06,
				"solid"
			)
		end)
	end,
}

H.helmet_lamp = {
	-- the helmet rides on the crown with its brim above the eyes (the brim comes down to 0.14 of the
	-- head height above its middle), so it never covers them in the card view
	pre = function(ctx: Ctx)
		ctx.flags.hatLine = 0.14
	end,
	post = function(ctx: Ctx, A: Anatomy)
		local S = A.headSize
		local k = hk(A)
		-- the shell is a little wider and deeper than the head (owner 2026-12-06, Minecart Rat: "текстурка
		-- голови з шапочки вилазить"): at 0.98 x 1.0 of the head the head's sides showed through the dome
		-- and its front and back faces fought with the dome's
		local dome = A.head * T(0, 0.4 * S.Y, 0)
		local domeSize = Vector3.new(S.X * 1.06, S.Y * 0.5, S.Z * 1.06)
		Kit.mass(ctx, "Helmet", "a", dome, domeSize)
		box(ctx, "HelmetBrim", "a", dome * T(0, -0.22 * S.Y, 0.08 * S.Z), Vector3.new(S.X * 1.1, 0.07 * k, S.Z * 1.06))
		local lampAt = dome * CFrame.new(0, 0.02 * S.Y, -domeSize.Z / 2)
		box(ctx, "Lamp", C.flameY, lampAt, Vector3.new(0.34, 0.3, 0.2) * k, "neon")
	end,
}

H.horn_single = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = hk(A)
		local base = headPoint(A, 0, 0.8, 0.6)
		local dir = (A.head.UpVector + A.head.LookVector * 0.5).Unit
		local d, len = { 0.3, 0.21, 0.12 }, 0.36 * k
		for i = 1, 3 do
			local a = base + dir * len * (i - 1) - (if i == 1 then dir * 0.06 else Vector3.zero)
			Kit.seg(ctx, "Horn", if i % 2 == 1 then "a" else C.pearl, a, a + dir * len, d[i] * k, "shiny")
		end
		box(ctx, "HornTip", "a", Kit.alongY(base + dir * len * 3.08, dir), Vector3.new(0.08, 0.12, 0.08) * k)
	end,
}

H.horns_curl = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = hk(A)
		pair(function(s: number)
			-- ram horn: rises from the crown, curls back and down, ends beside the cheek
			local p0 = headPoint(A, s * 0.55, 0.8, -0.1)
			local o = function(x: number, y: number, f: number): Vector3
				return p0 + hoff(A, s * x, y, f)
			end
			-- Sweep outside the floppy ear before turning back up. Leave the open
			-- curl visible in profile and keep its tip clear of the cheek at five stars.
			local pts = {
				p0,
				o(0.32, 0.41, -0.17),
				o(0.69, 0.34, -0.50),
				o(0.88, -0.18, -0.56),
				o(0.93, -0.69, -0.09),
				o(0.89, -0.61, 0.46),
				o(0.78, -0.33, 0.58),
			}
			Kit.chain(ctx, "Horn", "a", pts, 0.4 * k, 0.21 * k)
		end)
	end,
}

H.horns_helmet = {
	post = function(ctx: Ctx, A: Anatomy)
		-- Let the winter coat slope from the high withers down to the rump.
		local B = A.bodySize
		Kit.wedge(
			ctx,
			"Mantle",
			"b",
			A.body * T(0, B.Y * 0.66, -B.Z * 0.19) * R(0, 180, 0),
			Vector3.new(B.X * 0.71, B.Y * 0.42, B.Z * 0.5)
		)
		local k = hk(A)
		local S = A.headSize
		local top = A.head * Vector3.new(0, S.Y / 2, -0.05 * S.Z)
		box(ctx, "HornBoss", "a", CFrame.new(top) * A.head.Rotation, Vector3.new(S.X * 1.1, 0.3 * k, S.Z * 0.5))
		pair(function(s: number)
			local p0 = top + A.head.RightVector * s * 0.5 * S.X
			-- Sweep down beside the cheek and hook back up beyond the shoulder.
			local pts = {
				p0,
				p0 + hoff(A, s * 0.24, -0.53, 0.04),
				p0 + hoff(A, s * 0.61, -0.47, 0.2),
				p0 + hoff(A, s * 0.75, 0.02, 0.31),
				p0 + hoff(A, s * 0.59, 0.36, 0.41),
			}
			Kit.chain(ctx, "Horn", "a", pts, 0.35 * k, 0.16 * k)
		end)
	end,
}

H.horns_straight = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = hk(A) * 1.1
		pair(function(s: number)
			-- The sky serpent's wider crest frames its two cheek fins.
			local spread = if ctx.has.aurora_fins then 0.69 else 0.38
			local base = headPoint(A, s * spread, 0.9, -0.2)
			local mid = base + (A.head.UpVector * 0.45 - A.head.LookVector * 0.35 + A.head.RightVector * s * 0.12) * k
			local tip = mid + (A.head.UpVector * 0.35 - A.head.LookVector * 0.42) * k
			seg(ctx, "Horn", "a", base - A.head.UpVector * 0.06, mid, 0.26 * k)
			seg(ctx, "Horn", "a", mid, tip, 0.15 * k)
		end)
	end,
}

H.horns_wide = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = hk(A)
		pair(function(s: number)
			local base = headPoint(A, s * 0.6, 0.7, 0)
			local p1 = base + hoff(A, s * 0.75, 0.1, 0)
			local p2 = p1 + hoff(A, s * 0.32, 0.6, 0.15)
			Kit.chain(ctx, "Horn", C.ivory, { base - hoff(A, s * 0.12, 0, 0), p1, p2 }, 0.32 * k, 0.2 * k)
		end)
	end,
}

H.mask_band = {
	shape = function(ctx: Ctx, A: Anatomy)
		local S = A.headSize
		local c = Kit.stepOf(S)
		local y = math.clamp(A.eyeY * S.Y / 2, -(S.Y / 2 - c - 0.18 * S.Y), S.Y / 2 - c - 0.18 * S.Y)
		if ctx.p.mask == "face" then
			-- a raccoon's mask (likeness re-check 2026-12-04: a band all round the head read as a
			-- headband): across the face and back over the cheeks only, the rest of the head bare
			local depth = S.Z * 0.36
			box(
				ctx,
				"Mask",
				"a",
				A.head * T(0, y, S.Z / 2 - depth / 2 + 0.03),
				Vector3.new(S.X + 0.06, S.Y * 0.34, depth)
			)
			lift(ctx, 0.04)
			ctx.flags.eyeBg = ctx.pal.a
			return
		end
		box(ctx, "Mask", "a", A.head * T(0, y, 0), Vector3.new(S.X + 0.06, S.Y * 0.34, S.Z + 0.06))
		lift(ctx, 0.04)
		ctx.flags.eyeBg = ctx.pal.a
	end,
}

local MELON_W, MELON_MOUTH_Y = 0.34, -0.5
H.melon_head = {
	-- the Beluga keeps its plan's eye size, which leaves the melon more room (Codex blind eye review
	-- 2026-12-10), and its smile sits a little lower, clear of the eyes
	pre = function(ctx: Ctx)
		ctx.flags.eyeOwnSize = true
		ctx.flags.mouthY = MELON_MOUTH_Y
	end,
	post = function(ctx: Ctx, A: Anatomy)
		-- a broad block bulging from the brow between and above the eyes, narrow enough to leave a gap
		-- of body colour beside each eye (Codex review 2026-12-10: at 0.44 of the body width it
		-- touched the eyes, and from the card view it hid part of the far eye)
		local B = A.bodySize
		local front = A.body * CFrame.new(0, B.Y * 0.3, -B.Z / 2)
		box(ctx, "Melon", "b", front * CFrame.new(0, 0, 0.22), Vector3.new(B.X * MELON_W, B.Y * 0.32, 0.6))
	end,
}

H.moss_tuft = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = hk(A)
		local top = Kit.surf(A.head, A.headSize, V(0, 1, 0.05))
		local rot = A.head.Rotation
		box(ctx, "Moss", "a", CFrame.new(top + V(0, 0.12, 0) * k) * rot, Vector3.new(0.5, 0.36, 0.5) * k)
		pair(function(s: number)
			box(
				ctx,
				"Moss",
				C.moss,
				CFrame.new(top + V(s * 0.24, 0.06, -0.12) * k) * rot,
				Vector3.new(0.34, 0.3, 0.34) * k
			)
		end)
		seg(ctx, "Sprout", C.leaf, top + V(0, 0.25, 0) * k, top + V(0, 0.62, 0.05) * k, 0.1 * k)
	end,
}

H.multi_heads = {
	post = function(ctx: Ctx, A: Anatomy)
		local root = A.joints[1] or A.neck.Position
		local hs = tonumber(ctx.p.hs) or 1
		pair(function(s: number)
			local pts = { root + V(s * 0.3, 0, 0), root + V(s * 0.95, 0.6, 0.2), root + V(s * 1.35, 1.0, 0.35) }
			Kit.chain(ctx, "Neck", "b", pts, 0.54, 0.46)
			-- turned only a little outwards, so from a three-quarter view the far head still shows its
			-- face; big eyes so both side faces read at phone size
			local hcf = CFrame.new(root + V(s * 1.55, 1.25, 0.55)) * R(0, -s * 10, 0)
			local hsz = Vector3.new(1.05, 0.92, 0.98) * hs
			Kit.mass(ctx, "Head", "b", hcf, hsz)
			-- a low snout with the eyes above it
			local snoutY = -0.28 * hsz.Y
			box(ctx, "Snout", "s", hcf * T(0, snoutY, hsz.Z * 0.5), Vector3.new(0.5, 0.28, 0.36) * hs)
			local d = 0.4 * math.min(hsz.X, hsz.Y)
			for _, cf in Features.eyeFrames(hcf, hsz, "front", 0.5, 0.24, d, snoutY + 0.14 * hs) do
				Features.eye(ctx, A, cf, d, ctx.pal.b)
			end
		end)
	end,
}

H.mushroom_cap = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = hk(A)
		local S = A.headSize
		-- The stem seats behind the eye bumps. The brim spans both eyes from above
		-- so the white spots and red dome still read at card size.
		local crown = A.head * CFrame.new(0, S.Y / 2, S.Z * 0.21)
		box(ctx, "MushroomStem", "s", crown * CFrame.new(0, 0.31 * k, 0), Vector3.new(0.94, 0.85, 0.6) * k)
		local brim = crown * CFrame.new(0, 0.78 * k, 0)
		box(ctx, "MushroomCap", "a", brim, Vector3.new(3.36, 0.25, 2.14) * k)
		local capCf = brim * CFrame.new(0, 0.26 * k, 0)
		local size = Vector3.new(2.71, 0.47, 1.8) * k
		Kit.mass(ctx, "MushroomCap", "a", capCf, size)
		Kit.sides({ V(-3.7, 1, 1.14), V(0, 1, -1.53) }, function(d: Vector3)
			Kit.patch(ctx, "CapSpot", C.white, capCf, size, d, 0.46 * k)
		end)
	end,
}

H.nose_ring = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = hk(A)
		local c = A.nose - A.head.UpVector * 0.26 * k + A.head.LookVector * 0.02 * k
		local face = CFrame.new(c) * A.head.Rotation
		-- a square gold ring hanging under the nose: a gold frame with a dark hole in its middle
		box(ctx, "NoseRing", C.gold, face, Vector3.new(0.46, 0.4, 0.08) * k, "shiny")
		box(ctx, "NoseRingHole", C.dark, face * CFrame.new(0, 0.02 * k, -0.02), Vector3.new(0.24, 0.2, 0.08) * k)
	end,
}

H.palm_antlers = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = hk(A) * 1.1
		pair(function(s: number)
			local base = headPoint(A, s * 0.45, 0.9, -0.1)
			local stem = base + V(s * 0.45, 0.3, 0) * k
			seg(ctx, "Antler", "a", base - V(0, 0.06, 0), stem, 0.2 * k)
			local tip = stem + V(s * 0.95, 0.55, -0.1) * k
			plate(ctx, "AntlerPalm", "a", stem, tip, V(0, 0.6, 0.8), 0.8 * k, 0.15 * k)
			for _, t in { 0.45, 0.9 } do
				local q = stem:Lerp(tip, t) + V(0, 0.22, -0.05) * k
				seg(ctx, "AntlerTine", "a", q, q + V(s * 0.05, 0.4, 0.05) * k, 0.13 * k)
			end
		end)
	end,
}

H.pink_nose = {
	shape = function(ctx: Ctx, A: Anatomy)
		if ctx.speciesId ~= "gorge_possum" then
			return
		end
		-- Smoky eye patches leave a pale stripe down the possum's muzzle.
		local d, frames = eyePlan(ctx, A)
		local coat = ctx.pal.b:Lerp(C.dark, 0.45)
		for _, cf in frames do
			box(ctx, "EyePatch", coat, cf * CFrame.new(0, -0.06 * d, 0), Vector3.new(1.32 * d, 1.28 * d, 0.08))
		end
		lift(ctx, 0.04)
		ctx.flags.eyeBg = coat
	end,
	post = function(ctx: Ctx, A: Anatomy)
		local k = hk(A)
		local c = A.nose + A.head.LookVector * 0.04 * k
		if ctx.p.star then
			-- a star nose (Codex likeness review 2026-12-04: the small star vanished into the face):
			-- a pink disc ringed by six rays pointing out, half again as wide as the snout
			box(ctx, "PinkNose", "a", CFrame.new(c) * A.head.Rotation, Vector3.new(0.36, 0.32, 0.3) * k)
			-- the upper rays run out nearly level, so none of them stands in front of an eye
			for _, deg in { 90, 270, 12, 168, -38, 218 } do
				local a = math.rad(deg)
				local out = A.head.RightVector * math.cos(a) + A.head.UpVector * math.sin(a)
				local q = c + out * 0.34 * k + A.head.LookVector * 0.03 * k
				box(
					ctx,
					"NoseRay",
					"a",
					CFrame.fromMatrix(q, out:Cross(A.head.LookVector), out),
					Vector3.new(0.16, 0.34, 0.2) * k
				)
			end
		else
			box(ctx, "PinkNose", "a", CFrame.new(c) * A.head.Rotation, Vector3.new(0.42, 0.34, 0.3) * k)
		end
	end,
}

H.puff_throat = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = hk(A)
		local S = A.headSize
		local c = A.head * T(0, -0.42 * S.Y, 0.3 * S.Z)
		box(ctx, "ThroatBubble", "a", c, Vector3.new(0.86, 0.66, 0.74) * k, "glass")
		box(ctx, "ThroatGlow", "a", c, Vector3.new(0.5, 0.38, 0.42) * k, "neon")
	end,
}

H.red_crown = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = hk(A)
		local top = Kit.surf(A.head, A.headSize, V(0, 1, 0.15))
		box(ctx, "RedCrown", "a", CFrame.new(top) * A.head.Rotation, Vector3.new(0.5, 0.36, 0.6) * k)
	end,
}

H.reed_crest = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = hk(A)
		local base = Kit.surf(A.head, A.headSize, V(0, 1, 0)) - V(0, 0.06, 0)
		local mid = base + V(0, 0.55, -0.1) * k
		local tip = mid + V(0, 0.45, -0.3) * k
		Kit.chain(ctx, "Reed", C.leaf, { base, mid, tip }, 0.14 * k, 0.12 * k)
		box(ctx, "Cattail", Color3.fromHex("#7A4E2E"), Kit.alongY(tip, tip - mid), Vector3.new(0.24, 0.5, 0.24) * k)
	end,
}

H.rhino_horn = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = hk(A) * 1.3
		local base = headPoint(A, 0, 0.3, 1) - A.head.LookVector * 0.06
		local pts = { base, base + hoff(A, 0, 0.35, 0.45) * 1.3, base + hoff(A, 0, 0.95, 0.32) * 1.3 }
		Kit.chain(ctx, "Horn", "a", pts, 0.34 * k, 0.2 * k)
		-- a puff of smoke rising from the horn tip: three growing puffs, each overlapping the one
		-- below and the first on the tip, so it reads as one plume and never as a loose cube
		local at = pts[3] + Vector3.new(0, 0.16, 0) * k
		for i, step in { Vector3.zero, Vector3.new(0.1, 0.3, 0.06), Vector3.new(0.16, 0.36, 0.1) } do
			at += step * k
			local d = (0.26 + i * 0.08) * k
			-- smoke drifts to one side (owner review 2026-12-04: three straight or moved plumes all
			-- read worse, as a periscope, vents or a chimney)
			Kit.oneSided("drift", {
				box(ctx, "Smoke", C.smoke, CFrame.new(at) * R(0, i * 20, 0), Vector3.new(d, d * 0.9, d), "glass"),
			})
		end
	end,
}

-- A golem's stone back (spec rev 84: a grey pup alone read as any dog): a pair of rough boulders on
-- the shoulders and a flatter slab on the rump, in the lighter stone, each turned a little off square
H.rock_lumps = {
	post = function(ctx: Ctx, A: Anatomy)
		-- a stone body cracked by the forge's heat round its glowing core. Blind re-check 2
		-- (2026-12-04): zigzag seams lying in the flanks and across the rump stuck out of the body's
		-- outline as orange strips from the front and side. Now four short glowing cracks run out
		-- sideways from the chest core's rim, in the rim's own plane, as thick as it and within its
		-- height, so from the side they hide in the rim's edge and from the front they stay on the
		-- chest (chest_core places the rim the same way)
		local k = bk(A)
		local up = if ctx.plan == "quad" then -0.12 else 0.3
		local at = Kit.onSurf(A.body, A.bodySize, V(0, up, 1), 0.02)
		local r = CHEST_RIM * k / 2
		pair(function(s: number)
			for _, v in { 1, -1 } do
				local p0 = at * Vector3.new(s * r * 0.9, 0, v * r * 0.5)
				local p1 = at * Vector3.new(s * r * 1.45, 0, v * r * 0.86)
				plate(ctx, "Crack", "a", p0, p1, at.YVector, 0.08 * k, 0.12 * k, "neon")
			end
		end)
	end,
}
H.striped_beak = {
	pre = function(ctx: Ctx)
		ctx.flags.noBeak = true
	end,
	-- the tall beak sits low on the face; the eyes stay above it
	shape = function(_ctx: Ctx, A: Anatomy)
		A.snoutTop = math.max(A.snoutTop, -0.25 * A.headSize.Y + 0.25 * hk(A) + 0.05)
	end,
	post = function(ctx: Ctx, A: Anatomy)
		local k = hk(A)
		local S = A.headSize
		local F = A.head * CFrame.new(0, -0.35 * S.Y, -S.Z / 2)
		-- a tall puffin beak (likeness review 2026-12-04: a shallow spike vanished at three-quarter):
		-- a grey base plate, a yellow stripe, then a deep orange triangle pointing forwards at
		-- mid-height, as deep at its root as it is long (two wedges, the lower one upside down)
		box(ctx, "BeakBase", C.smoke, F * T(0, 0, 0.02 * k), Vector3.new(0.62, 0.86, 0.12) * k)
		box(ctx, "BeakStripe", C.flameY, F * T(0, 0, 0.1 * k), Vector3.new(0.56, 0.8, 0.12) * k)
		local half = Vector3.new(0.52, 0.38, 0.5) * k
		Kit.wedge(ctx, "Beak", "a", F * T(0, half.Y / 2, 0.16 * k + half.Z / 2), half)
		Kit.wedge(ctx, "Beak", "a", F * T(0, -half.Y / 2, 0.16 * k + half.Z / 2) * R(0, 0, 180), half)
	end,
}

H.sun_crown = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = hk(A)
		-- the inner pair stands in front of the ears (Codex pet review 2026-12-10: at (0.5, 0.85, 0)
		-- they ran through the ears, which stand across the head)
		local list = {
			{ d = V(0, 1, 0.15), n = 0.8 },
			{ d = V(0.5, 0.85, 0.36), n = 0.62 },
			{ d = V(-0.5, 0.85, 0.36), n = 0.62 },
			{ d = V(0.82, 0.5, -0.1), n = 0.45 },
			{ d = V(-0.82, 0.5, -0.1), n = 0.45 },
		}
		for _, e in list do
			Kit.spike(ctx, "SunSpike", C.flameY, A.head, A.headSize, e.d, e.n * k, 0.22 * k, nil, "neon")
		end
	end,
}

H.whiskers = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = hk(A)
		pair(function(s: number)
			local base = A.nose - A.head.UpVector * 0.08 * k + A.head.RightVector * s * 0.16 * k
			for _, y in { 0.14, -0.12 } do
				-- each whisker roots a little apart, so the two never lie flat on each other
				local root = base + A.head.UpVector * (y * 0.45 * k)
				local tip = root + (A.head.RightVector * s * 0.78 + A.head.UpVector * y - A.head.LookVector * 0.05) * k
				seg(ctx, "Whisker", "a", root, tip, 0.06 * k)
			end
		end)
	end,
}

H.wide_mouth = {
	pre = function(ctx: Ctx)
		ctx.flags.noMouth = true
	end,
	post = function(ctx: Ctx, A: Anatomy)
		-- a smile running across the whole face with the tongue peeking out under its middle
		local k = hk(A)
		local _, centre, normal = Features.smile(ctx, A, "WideMouth", "a", A.headSize.X * 0.9, -0.5, 0.82)
		local at = centre - A.head.UpVector * (0.1 * k) + normal * (0.0 * k)
		box(ctx, "Tongue", C.pink, Kit.facing(at, normal, A.head.UpVector), Vector3.new(0.36, 0.14, 0.12) * k)
	end,
}

-- The Pearl Leviathan's face (owner 2026-12-09: "what's wrong with its face", then, after two failed
-- blind reviews of a pearl held in the mouth (a tooth, a grin, a bib, a sugar cube), "remove that
-- pearl altogether"). The face is the plain head with its eyes and a small closed smile, as low as the
-- face allows (dev: just under the eyes it joined them like glasses): snout and lower jaw are the one
-- head shape, and nothing stands out below or in front of it (the serpent plan skips its pale jaw slab:
-- `noJaw`). On each cheek, behind the eyes, three mint rays fan back and up from staggered roots
-- (none crossing another), mirrored: fins from the side, slim gills beside the face from the front
-- (round 2: rays straight out sideways at eye height read as ears). Bigger eyes than the family's.
H.cheek_fans = {
	pre = function(ctx: Ctx)
		ctx.flags.noJaw = true
		ctx.flags.mouth = 0.24
		ctx.flags.mouthY = -0.72
	end,
	shape = function(ctx: Ctx, A: Anatomy)
		local Hd, S = A.head, A.headSize
		A.eyeScale = 1.4
		local k = S.X / 1.3
		pair(function(s: number)
			-- roots on the side of the head (head-local height and depth as shares of its size), the
			-- ray's direction (out, up, back) and its length; the tips stay under the head's top
			local rays = {
				{ y = 0.04, z = 0.06, dir = Vector3.new(0.26, 0.46, 0.84), len = 0.8 },
				{ y = -0.14, z = 0.16, dir = Vector3.new(0.3, 0.2, 0.93), len = 0.95 },
				{ y = -0.32, z = 0.26, dir = Vector3.new(0.3, -0.04, 0.95), len = 0.74 },
			}
			for _, r in rays do
				local root = Hd * Vector3.new(s * (S.X / 2 - 0.08), r.y * S.Y, r.z * S.Z)
				local out = Hd:VectorToWorldSpace(Vector3.new(s * r.dir.X, r.dir.Y, r.dir.Z)).Unit
				local side = Hd:VectorToWorldSpace(Vector3.new(s, 0, 0))
				local nrm = (side - out * side:Dot(out)).Unit
				local up = nrm:Cross(out).Unit
				local len = r.len * k
				local at = root + out * (len / 2 - 0.06)
				box(ctx, "HeadFin", "s", CFrame.fromMatrix(at, out, up, nrm), Vector3.new(len, 0.2 * k, 0.08))
			end
		end)
	end,
}

-- neck and chest ---------------------------------------------------------------------------------

H.bell_collar = {
	post = function(ctx: Ctx, A: Anatomy)
		-- a square band of four bars hugging the neck (open in the middle: no slab showing through
		-- a crystal body), the bell hanging under its front
		local r = A.neckR
		local d = 0.18 * r + 0.07
		local bars = Kit.collar(ctx, "Collar", C.red, A.neck, neckShells(ctx), r * 1.1, 0.02, d)
		local front = bars[1].CFrame
		box(ctx, "Bell", C.gold, front * CFrame.new(0, -r * 0.3, -d * 0.2), Vector3.new(0.62, 0.62, 0.62) * r, "shiny")
	end,
}

H.bib = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = bk(A)
		Kit.patch(ctx, "Bib", "s", A.body, A.bodySize, V(0, 0.15, 1), 0.9 * k, 0.7 * k)
		Kit.patch(ctx, "Bib", "s", A.head, A.headSize, V(0, -1, 0.55), 0.6 * hk(A), 0.5 * hk(A))
	end,
}

H.chest_core = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = bk(A)
		-- on a four-legged pup the head hangs over the top of the chest: the core sits low on the
		-- chest between the forelegs, where the card camera sees it (likeness review 2026-12-04)
		local up = if ctx.plan == "quad" then -0.12 else 0.3
		local at = Kit.onSurf(A.body, A.bodySize, V(0, up, 1), 0.02)
		-- the rim and the core a size up from the first likeness pass (blind re-check 2, 2026-12-04:
		-- the golem read came only from the glow); the core stands only a little proud of the rim (an
		-- orange edge showed on the chest from the side)
		box(ctx, "CoreRim", "s", at, Vector3.new(CHEST_RIM, 0.12, CHEST_RIM) * k)
		box(ctx, "Core", "a", at * CFrame.new(0, 0.05 * k, 0) * R(0, 45, 0), Vector3.new(0.52, 0.1, 0.52) * k, "neon")
	end,
}

H.fluff_collar = {
	post = function(ctx: Ctx, A: Anatomy)
		local r = A.neckR
		-- The fox kit's ruff fans out past the cheeks, then steps down
		-- to a little bib. Keep the front of the muzzle uncovered.
		Kit.mass(ctx, "Collar", "s", A.neck, Vector3.new(r * 3.55, r * 0.98, r * 2.68))
		pair(function(s: number)
			box(
				ctx,
				"Fluff",
				"s",
				A.neck * T(s * 1.76 * r, 0.04 * r, 0.28 * r) * R(0, 0, s * 23),
				Vector3.new(1.16, 0.82, 1.65) * r
			)
			box(
				ctx,
				"Fluff",
				"s",
				A.neck * T(s * 1.32 * r, -0.45 * r, 0.69 * r) * R(0, 0, s * 34),
				Vector3.new(1.14, 0.8, 1.18) * r
			)
		end)
		box(ctx, "Fluff", "s", A.neck * T(0, -0.48 * r, 1.08 * r), Vector3.new(1.52, 0.86, 0.75) * r)
	end,
}

H.gold_band = {
	post = function(ctx: Ctx, A: Anatomy)
		-- a gold band across the chest under the chin with a bead hanging from its middle (owner
		-- review 2026-12-04: a square collar round the neck read as a picture frame, a V of bars as
		-- crossed sticks)
		local r = A.neckR
		local d = 0.1 + 0.06 * r
		local fwd = A.body.LookVector
		local inside = A.neck.Position - Vector3.new(0, r * 0.5, 0) - fwd * 0.3
		local p = Kit.exit(Kit.shells(ctx, { "Body", "Belly" }), inside, fwd) or inside
		local at = CFrame.new(p) * A.body.Rotation
		box(ctx, "GoldBand", "a", at, Vector3.new(r * 2.1, d, d * 0.8), "shiny")
		box(
			ctx,
			"GoldBead",
			"a",
			at * CFrame.new(0, -d * 0.95, -d * 0.3) * R(0, 0, 45),
			Vector3.new(d * 1.3, d * 1.3, d * 1.6),
			"shiny"
		)
	end,
}

H.moon_mark = {
	post = function(ctx: Ctx, A: Anatomy)
		-- a glowing crescent on the chest: three bars lying on the front face, opening to one side
		-- like a drawn moon (owner review 2026-12-04: turned horns-up it read as a crown)
		local n = A.body.LookVector
		local pts = {}
		for _, d in { V(-0.05, 0.42, 1), V(-0.24, 0.24, 1), V(-0.26, 0.02, 1), V(-0.08, -0.16, 1) } do
			table.insert(pts, Kit.surf(A.body, A.bodySize, d) + n * 0.02)
		end
		Kit.oneSided("crescent", {
			seg(ctx, "MoonMark", "a", pts[1], pts[2], 0.15, "neon"),
			seg(ctx, "MoonMark", "a", pts[2], pts[3], 0.24, "neon"),
			seg(ctx, "MoonMark", "a", pts[3], pts[4], 0.15, "neon"),
		})
	end,
}

H.scarf = {
	post = function(ctx: Ctx, A: Anatomy)
		-- a square roll of four bars around the neck (open in the middle: no slab through a crystal
		-- body) with one end hanging down the chest. It sits under the snout: a muzzle that hangs
		-- below the head would otherwise have the front bar run through it
		local r = A.neckR
		local d = r * 0.5
		local neck = A.neck
		local low = math.huge
		for _, rec in ctx.recs do
			local base = Kit.baseName(rec.part.Name)
			if base == "Muzzle" or base == "Snout" or base == "Nose" or base == "Beak" or base == "Trunk" then
				low = math.min(low, rec.part.CFrame.Position.Y - Kit.extent(rec, Vector3.yAxis))
			end
		end
		local ceiling = low - d * 0.75 - 0.05
		if ctx.plan == "quad" then
			-- on four paws (spec rev 84: the polar cub) the head sits on the front of the torso and a
			-- level roll round the neck point would circle the whole torso: the scarf is a band round
			-- the shoulders just behind the head, its end hanging down one shoulder
			local B = A.bodySize
			local w = B.Z * 0.17
			local backZ = A.head.Position.Z + A.headSize.Z / 2 - A.body.Position.Z
			local off = math.clamp(backZ + w / 2 + 0.02, -B.Z / 2 + w / 2, B.Z / 2 - w / 2)
			-- "solid": a knitted scarf is never see-through, and see-through it was drawn across the
			-- crystal cub's head in the card view (Codex pet review 2026-12-10)
			band(ctx, "Scarf", C.red, A.body, B, 3, off, w, 0.05, "solid")
			local cub = ctx.speciesId == "polar_cub"
			local knit = if cub then w * 1.55 else w
			local top = A.body * Vector3.new(B.X / 2 + 0.1, B.Y * (if cub then 0.28 else 0.2), off)
			-- Let the knitted end stream back along the bear's flank.
			local endPoint = if cub
				then top + Vector3.new(0, B.Y * 0.72, B.Z * 0.675)
				else top - Vector3.new(0, B.Y * 0.62, 0) + Vector3.new(0, 0, -0.06)
			Kit.oneSided("scarf_knot", {
				plate(ctx, "ScarfEnd", C.red, top, endPoint, Vector3.xAxis, knit * 0.9, 0.12, "solid"),
				plate(
					ctx,
					"ScarfStripe",
					C.white,
					top:Lerp(endPoint, 0.6),
					top:Lerp(endPoint, 0.78),
					Vector3.xAxis,
					knit * 0.94,
					0.16,
					"solid"
				),
			})
			return
		elseif neck.Position.Y > ceiling then
			neck = neck - Vector3.new(0, neck.Position.Y - ceiling, 0)
		end
		local bars = Kit.collar(ctx, "Scarf", C.red, neck, neckShells(ctx), r * 1.3, 0.02, d)
		local front = bars[1].CFrame
		local top = front * Vector3.new(r * 0.5, 0, -r * 0.05)
		local bottom = top + Vector3.new(0.1, -r * 1.5, 0) + A.neck.LookVector * 0.08
		-- the knot's end hangs to one side on purpose
		Kit.oneSided("scarf_knot", {
			plate(ctx, "ScarfEnd", C.red, top, bottom, A.neck.LookVector, r * 0.6, r * 0.2),
			plate(
				ctx,
				"ScarfStripe",
				C.white,
				top:Lerp(bottom, 0.6),
				top:Lerp(bottom, 0.78),
				A.neck.LookVector,
				r * 0.64,
				r * 0.26
			),
		})
	end,
}

-- holding ----------------------------------------------------------------------------------------

H.held_acorn = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = bk(A)
		local c = A.hold
		box(ctx, "Acorn", Color3.fromHex("#C98A45"), CFrame.new(c), Vector3.new(0.52, 0.6, 0.52) * k)
		box(ctx, "AcornCap", "a", CFrame.new(c + Vector3.new(0, 0.3 * k, 0)), Vector3.new(0.62, 0.24, 0.62) * k)
		seg(ctx, "AcornStem", "a", c + Vector3.new(0, 0.38 * k, 0), c + Vector3.new(0, 0.58 * k, 0), 0.1 * k)
	end,
}

H.held_shell = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = bk(A)
		-- Broad pale whisker pads frame the muzzle. Carry the clam just below the chin.
		local h = A.headSize
		pair(function(s: number)
			box(
				ctx,
				"Cheek",
				"s",
				A.head * T(s * h.X * 0.295, -h.Y * 0.259, h.Z * 0.435),
				Vector3.new(0.68, 0.315, 0.415) * hk(A)
			)
		end)
		local grip = A.hold + (A.body.LookVector * 0.35 - A.body.UpVector * 0.025) * k
		local face = Kit.facing(grip, A.body.LookVector + Vector3.new(0, 0.25, 0), Vector3.yAxis)
		box(ctx, "Clam", Color3.fromHex("#A2E0DB"), face, Vector3.new(0.94, 0.75, 0.18) * k, "shiny")
		-- ribs fanning from the hinge: one up the middle and one leaning to each side
		local rib = Color3.fromHex("#34858E")
		box(ctx, "ClamRidge", rib, face * CFrame.new(0, 0, -0.1 * k), Vector3.new(0.12, 0.6, 0.06) * k)
		pair(function(s: number)
			box(
				ctx,
				"ClamRidge",
				rib,
				face * CFrame.new(s * 0.14 * k, -0.04 * k, -0.1 * k) * R(0, 0, -s * 30),
				Vector3.new(0.1, 0.5, 0.05) * k
			)
		end)
	end,
}

H.mortar = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = bk(A)
		local c = A.hold + Vector3.new(0, -0.1 * k, 0.08 * k)
		box(ctx, "Mortar", C.stone, CFrame.new(c), Vector3.new(0.72, 0.5, 0.72) * k)
		box(ctx, "MortarBowl", C.dark, CFrame.new(c + Vector3.new(0, 0.22 * k, 0)), Vector3.new(0.52, 0.1, 0.52) * k)
		-- the pestle leans back towards the pet, not to a side
		seg(ctx, "Pestle", C.ivory, c + Vector3.new(0, 0.1 * k, 0), c + Vector3.new(0, 0.75, 0.3) * k, 0.15 * k)
	end,
}

H.dream_bubbles = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = hk(A)
		local n = A.nose
		-- they rise from the trunk tip back past the cheek to above the side of the head, below the
		-- eyes or out to the side of them, never in their line of sight (V's third value is forward)
		local bubbles: { { at: Vector3, paint: Paint, d: number } } = {
			{ at = V(0.55, 0.15, -0.1), paint = "a", d = 0.34 },
			{ at = V(1.15, 0.94, -0.66), paint = C.auroraC, d = 0.5 },
			{ at = V(1.3, 2.1, -2.27), paint = C.pink, d = 0.68 },
		}
		for i, b in bubbles do
			local bubble = box(
				ctx,
				"Bubble",
				b.paint,
				CFrame.new(n + b.at * k) * R(0, i * 20, 0),
				Vector3.one * (b.d * k),
				"glass"
			)
			Kit.detached(bubble)
			Kit.oneSided("drift", { bubble })
		end
	end,
}

-- back, body and shell ---------------------------------------------------------------------------

H.amber_crystals = {
	post = function(ctx: Ctx, A: Anatomy)
		local list = if #A.segs > 1 then A.segs else { { cf = A.body, size = A.bodySize } }
		local n = 0
		for i = 2, #list do
			if n >= 4 then
				break
			end
			local sg = list[i]
			local h = sg.size.Y * (0.75 - n * 0.08)
			crystal(ctx, "AmberCrystal", "a", sg.cf, sg.size, V(0, 1, 0), h, h * 0.42, "neon")
			if #A.segs > 1 then
				Kit.oneSided("winding_body", { ctx.recs[#ctx.recs].part })
			end
			n += 1
		end
	end,
}

H.aurora_fins = {
	post = function(ctx: Ctx, A: Anatomy)
		local colors = { C.auroraG, C.auroraC, C.auroraV }
		-- The dorsal ribbon crests over the shoulders and again near the tail.
		local waves = { V(-0.55, 1.48, -0.79), V(-0.87, 1.22, -0.55), V(0.31, 0.65, -0.4), V(0.73, 1.64, -0.5) }
		local n = 0
		for i = 2, #A.segs, 2 do
			local sg = A.segs[i]
			local p0 = Kit.surf(sg.cf, sg.size, Vector3.yAxis)
			local fin = plate(
				ctx,
				"AuroraFin",
				colors[n % 3 + 1],
				p0 - Vector3.new(0, 0.12, 0),
				p0 + (waves[n + 1] or V(0, 0.8, -0.5)) * sg.size.X,
				Vector3.xAxis,
				0.56 * sg.size.X,
				0.1,
				"neon"
			)
			fin.Transparency = 0.25
			Kit.oneSided("winding_body", { fin })
			n += 1
		end
	end,
}

H.back_fins = {
	post = function(ctx: Ctx, A: Anatomy)
		for i = 2, #A.segs, 2 do
			local sg = A.segs[i]
			local p0 = Kit.surf(sg.cf, sg.size, Vector3.yAxis)
			Kit.oneSided("winding_body", {
				Kit.wedge(
					ctx,
					"BackFin",
					"s",
					CFrame.new(p0 + Vector3.new(0, 0.25 * sg.size.Y, 0)) * sg.cf.Rotation,
					Vector3.new(0.12, 0.6 * sg.size.Y, 0.7 * sg.size.Z)
				),
			})
		end
	end,
}

H.back_plates = {
	post = function(ctx: Ctx, A: Anatomy)
		local L = A.bodySize.Z
		for i, f in { 0.32, 0.08, -0.16, -0.38 } do
			local base = Kit.surf(A.body, A.bodySize, V(0, 1, f * 2))
			local h = (0.62 - i * 0.06) * bk(A)
			-- neighbouring plates overlap; alternate widths and heights so no two faces share a plane
			Kit.wedge(
				ctx,
				"BackPlate",
				"a",
				CFrame.new(base + Vector3.new(0, h * 0.35 + (i % 2) * 0.05, 0)) * A.body.Rotation,
				Vector3.new(0.16 - (i % 2) * 0.05, h, L * 0.2),
				"neon"
			)
		end
	end,
}

H.back_sail = {
	post = function(ctx: Ctx, A: Anatomy)
		-- a basilisk's sail (likeness review 2026-12-04: a square sail read as a dimetrodon's): a short
		-- rise at the shoulders to a peak, then a long slope down to the base of the tail, the
		-- mushroom spots on its sides
		local k = bk(A)
		local B = A.bodySize
		local top = B.Y / 2 - 0.04
		-- low enough to stay behind the head and its crest from the front (likeness re-check
		-- 2026-12-04: a taller sail stood over the head as a thin rod; blind re-check 2: its top
		-- still showed over the crest as a small block, so the head is held higher, hd < 0)
		local h = 0.91 * k
		local fFront, fPeak, fBack = B.Z * 0.3, -B.Z * 0.04, -B.Z * 0.5
		Kit.wedge(
			ctx,
			"Sail",
			"s",
			A.body * T(0, top + h / 2, (fFront + fPeak) / 2),
			Vector3.new(0.3, h, fFront - fPeak)
		)
		local rear = A.body * T(0, top + h / 2, (fPeak + fBack) / 2) * R(0, 180, 0)
		Kit.wedge(ctx, "Sail", "s", rear, Vector3.new(0.3, h, fPeak - fBack))
		pair(function(s: number)
			box(
				ctx,
				"SailSpot",
				"a",
				A.body * T(s * 0.16, top + h * 0.36, fPeak - (fPeak - fBack) * 0.22),
				Vector3.new(0.08, 0.35, 0.45) * k
			)
		end)
	end,
}

H.back_stripe = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = bk(A)
		local B = A.bodySize
		-- `stripe = "dark"`: the accent instead of the light coat (a sugar glider's dark dorsal
		-- stripe and tail tip; a skunk's stays white)
		local paint: Paint = if ctx.p.stripe == "dark" then "a" else "s"
		local S = A.headSize
		if ctx.p.stripe == "dark" then
			-- on the top faces only, crown to rump (blind re-check 2, 2026-12-04: a band wrapping the
			-- head and body lengthwise showed as a dark outline from the side and a necktie down
			-- the chest)
			-- each patch ends 0.08 short of its top face's ends (blind re-check 3 round, 2026-12-05:
			-- ends flush with the face's ends were pushed past them and hung over the edges as thin
			-- dark lines)
			local function inset(size: Vector3): number
				return size.Z - 2 * Kit.stepOf(size) - 0.16
			end
			Kit.patch(ctx, "Stripe", paint, A.body, B, Vector3.yAxis, B.X * 0.24, inset(B))
			Kit.patch(ctx, "Stripe", paint, A.head, S, Vector3.yAxis, S.X * 0.2, inset(S))
		else
			band(ctx, "Stripe", paint, A.body, B, 1, 0, B.X * 0.24, 0.025)
			band(ctx, "Stripe", paint, A.head, S, 1, 0, S.X * 0.2, 0.025)
		end
		local tip = if paint == "a" then 0.36 else 0.48 -- the dark tip no thicker than a tapered tail
		box(ctx, "TailStripe", paint, CFrame.new(A.tailTip) * A.body.Rotation, Vector3.one * tip * k)
	end,
}

H.back_tree = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = bk(A)
		-- the trunk climbs the back behind the head and the crown rises over it (owner review
		-- 2026-12-04: a tree standing on top of the back was hidden inside a big head, and its two
		-- side leaves showed at the back of the head like a second pair of eyes)
		local B = A.bodySize
		local base = A.body * Vector3.new(0, B.Y * 0.05, B.Z / 2 + 0.05 * k)
		local headTop = A.head.Position.Y + A.headSize.Y / 2
		local top = Vector3.new(base.X, math.max(headTop + 0.3 * k, base.Y + 1.35 * k), base.Z + 0.12 * k)
		seg(ctx, "Trunk", C.white, base - Vector3.new(0, 0.12, 0), top, 0.26 * k)
		box(ctx, "BarkMark", C.dark, Kit.alongY(base:Lerp(top, 0.55), top - base), Vector3.new(0.3, 0.08, 0.3) * k)
		-- one leafy crown: a block with a lower lobe each side, all one green
		Kit.mass(ctx, "Leaves", "a", CFrame.new(top + Vector3.new(0, 0.25, 0) * k), Vector3.new(1.1, 0.85, 1.0) * k)
		pair(function(s: number)
			box(
				ctx,
				"Leaves",
				"a",
				CFrame.new(top + Vector3.new(s * 0.64, 0.14, 0.04) * k),
				Vector3.new(0.78, 0.64, 0.7) * k
			)
		end)
	end,
}

-- An armadillo's armour (owner 2026-12-04: the rollshell read as a fox): a domed shell wider and
-- longer than the torso, hanging over the tops of the legs, with three raised bands round its middle
-- that break its top line; the shoulder and rump shields are the plain ends of the dome.
H.banded_shell = {
	post = function(ctx: Ctx, A: Anatomy)
		local B = A.bodySize
		local cf = A.body * CFrame.new(0, B.Y * 0.22, 0)
		local size = Vector3.new(B.X * 1.23, B.Y * 1.13, B.Z * 1.08)
		-- a deep step (bevel 0.3) rounds the dome's ends from the side and its top from the front
		Kit.mass(ctx, "Shell", "a", cf, size, nil, 0.3)
		-- The taller middle band arches over the back, leaving the rump clear.
		for _, f in { 0.17, 0, -0.17 } do
			band(ctx, "Band", "b", cf, size, 3, -f * size.Z, size.Z * 0.115, if f == 0 then 0.22 else 0.12, nil, 0.3)
		end
	end,
}

H.bark_stripes = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = bk(A)
		Kit.sides({ V(-1, 0.35, 0.3), V(-1, 0.08, -0.3) }, function(d: Vector3)
			Kit.patch(ctx, "BarkMark", "a", A.body, A.bodySize, d, 0.55 * k, 0.16 * k)
		end)
	end,
}

H.big_claws = {
	post = function(ctx: Ctx, A: Anatomy)
		-- broad digging hands turned out to the sides, three claw tips each (Codex likeness review
		-- 2026-12-04: the paws read as shoes)
		local k = bk(A)
		-- `claws`: claw length times this, their roots kept in the paw (a pocket gopher's long
		-- digging claws; blind re-check 2, 2026-12-04)
		local cl = tonumber(ctx.p.claws) or 1
		local cf = if cl == 1 then 0.4 else 0.25 + 0.15 * cl
		-- `pawTurn`: how far the hands turn out, in degrees (0: straight ahead under the legs, the
		-- claw tips in one even row; blind re-check 3 round, 2026-12-05: a gopher's turned hand
		-- showed its shaded inner side between the feet as a grey block and its claws as a staircase)
		local turn = tonumber(ctx.p.pawTurn) or 28
		pair(function(s: number)
			local f = A.feet[1]
			for i = 1, math.min(2, #A.feet) do
				if (A.feet[i].Position.X < 0) == (s < 0) then
					f = A.feet[i]
				end
			end
			if ctx.speciesId == "dusty_mole" then
				-- Outward-facing spades with a long middle claw and rosy palms.
				local palm = CFrame.new(f.Position) * T(s * 0.16 * k, 0.22 * k, 0.55 * k) * R(0, -s * 15, s * 9)
				box(ctx, "Paw", ctx.pal.s:Lerp(ctx.pal.a, 0.54), palm, Vector3.new(0.91, 0.32, 0.85) * k)
				for _, x in { -1, 0, 1 } do
					local claw = palm * T(x * 0.32 * k, 0, (if x == 0 then 0.57 else 0.52) * k) * R(0, -x * 8, 0)
					box(ctx, "Claw", C.ivory, claw, Vector3.new(0.23, 0.23, 0.48) * k)
				end
				return
			end
			-- the hand sits 0.16 out from the foot when turned out 28 degrees, half that straight ahead
			local out = 0.5 + 0.5 * turn / 28
			local c = CFrame.new(f.Position) * T(s * 0.16 * k * out, 0.12 * k, 0.24 * k) * R(0, -s * turn, 0)
			box(ctx, "Paw", "s", c, Vector3.new(0.84, 0.24, 0.62) * k)
			for _, x in { -0.28, 0, 0.28 } do
				box(ctx, "Claw", C.ivory, c * T(x * k, -0.03 * k, cf * k), Vector3.new(0.16, 0.14, 0.3 * cl) * k)
			end
		end)
	end,
}

H.big_quills = {
	post = function(ctx: Ctx, A: Anatomy)
		-- every quill stands on the top of the back (x right, f forwards, in shares of the top face)
		-- and fans up, back and out by its side position: none sticks out sideways like a rod
		local k = bk(A)
		local _, n, frame, hx, hz = Kit.face(A.body, A.bodySize, Vector3.yAxis)
		local right, back = A.body.RightVector, -A.body.LookVector
		-- (x across, 0, f forwards): the centre line and the left side, mirrored by Kit.sides
		local roots = { V(0, 0, 0.55), V(-0.5, 0, 0.38), V(-0.22, 0, -0.12), V(-0.8, 0, -0.15), V(-0.42, 0, -0.58) }
		Kit.sides(roots, function(at: Vector3, _s: number, i: number)
			local p = frame.Position + right * (at.X * hx) - back * (at.Z * hz)
			local out = (n + right * (at.X * 0.55) + back * 0.75).Unit
			Kit.spikeAt(
				ctx,
				"Quill",
				if i % 3 == 0 then "a" else "s",
				p,
				out,
				A.body,
				(1.0 - (i % 3) * 0.12) * k,
				0.2 * k
			)
		end)
	end,
}

-- A cooling crust broken into plates (likeness review 2026-12-04: one lid over straight walls read as
-- a box or a mimic): a broad plate over the back and a smaller one over each front corner, lower and
-- turned off square, on a glowing layer that shows in the cracks between them
H.crust_cap = {
	-- the Magma Slime keeps its plan's eye size (Codex blind eye review 2026-12-10: the fuller eyes
	-- read friendlier than the banded ones)
	pre = function(ctx: Ctx)
		ctx.flags.eyeOwnSize = true
	end,
	post = function(ctx: Ctx, A: Anatomy)
		-- on the plan's crown when it has one (the slime's), else on the body
		local host: CFrame = ctx.flags.crustCf or A.body
		local B: Vector3 = ctx.flags.crustSize or A.bodySize
		local top = host * CFrame.new(0, B.Y / 2, 0)
		if ctx.flags.crustPlates then
			-- cracked plates (the lava slime's dome; likeness re-check 2026-12-04: thick lids read as a
			-- volcano's cap): a glow over the top and four thin dark plates on it, a glowing seam
			-- left open between them
			box(
				ctx,
				"CrustGlow",
				C.flameO,
				top * CFrame.new(0, 0.03, 0),
				Vector3.new(B.X * 0.74, 0.1, B.Z * 0.72),
				"neon"
			)
			local gap = 0.12
			for _, f in { 1, -1 } do
				pair(function(s: number)
					local w = B.X * 0.37 - gap / 2
					local l = B.Z * (if f > 0 then 0.32 else 0.4) - gap / 2
					local x = s * (gap / 2 + w / 2)
					local z = -f * (gap / 2 + l / 2)
					local at = top * CFrame.new(x, 0.13, z) * R(0, s * f * 8, 0)
					box(ctx, "Crust", "a", at, Vector3.new(w, 0.14, l))
				end)
			end
			return
		end
		box(
			ctx,
			"CrustGlow",
			C.flameO,
			top * CFrame.new(0, 0.02, 0.04),
			Vector3.new(B.X * 0.8, 0.12, B.Z * 0.8),
			"neon"
		)
		Kit.sides({ Vector3.new(0, 0.3, 0.22), Vector3.new(-0.25, 0.22, -0.25) }, function(d: Vector3, s: number)
			local size = if s == 0
				then Vector3.new(B.X * 0.86, d.Y, B.Z * 0.44)
				else Vector3.new(B.X * 0.42, d.Y, B.Z * 0.38)
			local at = top * CFrame.new(d.X * B.X, d.Y * 0.5 + 0.02, d.Z * B.Z) * R(0, s * 9, s * 5)
			Kit.mass(ctx, "Crust", "a", at, size)
		end)
	end,
}

H.ember_spots = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = bk(A)
		if ctx.speciesId == "ember_salamander" then
			-- The raised tail no longer skims the ice. A low belly pad carries the slide
			-- between the splayed feet, keeping the legs free to fold.
			box(ctx, "Belly", "s", T(0, 0.18, 0.08), Vector3.new(0.68, 0.30, 1.76))
			-- A pair of swept flame tips growing from the same sail between the coals.
			local top = A.bodySize.Y / 2 - 0.055
			Kit.wedge(ctx, "Sail", C.flameR, A.body * T(0, top + 0.3, 0.39), Vector3.new(0.2, 0.6, 0.46))
			Kit.wedge(ctx, "Sail", C.flameO, A.body * T(0, top + 0.5, -0.17), Vector3.new(0.18, 1.0, 0.66))
			Kit.wedge(
				ctx,
				"Sail",
				C.flameY,
				A.body * T(0, top + 0.5, -0.58) * R(0, 180, 0),
				Vector3.new(0.16, 1.0, 0.16)
			)
			-- Two smouldering coals flank the sail. A single patch per side keeps
			-- the original 23-part cost in a fully populated Forge.
			local coal = ctx.pal.a:Lerp(C.flameR, 0.16)
			pair(function(s: number)
				Kit.patch(
					ctx,
					"EmberSpot",
					coal,
					A.body,
					A.bodySize,
					Vector3.new(s * 0.34, A.bodySize.Y / 2, 0.05),
					0.38 * k,
					nil,
					"neon"
				)
			end)
			return
		end
		local darkAccent = Kit.lum(ctx.pal.a) < 0.3
		-- spots apart on the back (points on the box top: a direction alone crowds them on a low body)
		local B = A.bodySize
		local list = {
			Vector3.new(0, B.Y / 2, -0.32 * B.Z),
			Vector3.new(-0.28 * B.X, B.Y / 2, 0.02 * B.Z),
			Vector3.new(0, B.Y / 2, 0.34 * B.Z),
		}
		Kit.sides(list, function(d: Vector3, _s: number, i: number)
			local w = (0.42 - (i % 2) * 0.08) * k
			if darkAccent then
				local spot = Kit.patch(ctx, "EmberSpot", "a", A.body, A.bodySize, d, w)
				box(
					ctx,
					"Ember",
					C.flameO,
					spot.CFrame * CFrame.new(0, 0.03, 0),
					Vector3.new(w * 0.45, 0.08, w * 0.45),
					"neon"
				)
			else
				Kit.patch(ctx, "Ember", "a", A.body, A.bodySize, d, w, nil, "neon")
			end
		end)
	end,
}

H.glow_dots = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = bk(A)
		-- Leave the centre line for the wavy crest. Match the two rows of
		-- luminous spots with a small cheek mark under each eye.
		local B, head = A.bodySize, A.headSize
		pair(function(s: number)
			for _, f in { 0.22, -0.27 } do
				box(
					ctx,
					"GlowDot",
					"a",
					A.body * T(s * B.X * 0.27, B.Y / 2, f * B.Z),
					Vector3.new(0.28, 0.08, 0.28),
					"neon"
				)
			end
			box(
				ctx,
				"GlowDot",
				"a",
				A.head * T(s * head.X * 0.41, -0.245, head.Z / 2),
				Vector3.new(0.2, 0.12, 0.08),
				"neon"
			)
		end)
		Kit.patch(ctx, "GlowDot", "a", A.head, A.headSize, V(0, 1, -0.2), 0.18 * k, nil, "neon")
	end,
}

H.newt_crest = {
	post = function(ctx: Ctx, A: Anatomy)
		-- a newt's low wavy crest (likeness review 2026-12-04: tall spines read as a spiny lizard's):
		-- thin wedges along the middle of the back about a quarter as tall as before, each rising
		-- towards the tail and sunk a little into the body
		local k = bk(A)
		local B = A.bodySize
		local len = B.Z * 0.84 / 4
		for i, h in { 0.16, 0.22, 0.2, 0.15 } do
			local f = B.Z * 0.36 - (i - 0.5) * len
			local cf = A.body * T(0, B.Y / 2 + h * k / 2 - 0.04, f)
			Kit.wedge(ctx, "Crest", "s", cf, Vector3.new(0.12 * k, h * k, len))
		end
	end,
}

H.glow_joints = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = bk(A)
		-- at most 8, taken as mirrored pairs (the left joint and its twin) and centre joints, so a
		-- cap never keeps one side's joint without the other's
		local list, count = {}, 0
		for _, j in A.joints do
			if j.X <= 1e-6 then
				local cost = if math.abs(j.X) < 1e-6 then 1 else 2
				if count + cost > 8 then
					break
				end
				table.insert(list, j)
				count += cost
			end
		end
		Kit.sides(list, function(j: Vector3)
			box(ctx, "GlowJoint", "s", CFrame.new(j), Vector3.new(0.26, 0.26, 0.26) * k, "neon")
		end)
	end,
}

H.glow_tail = {
	post = function(ctx: Ctx, A: Anatomy)
		local B = A.bodySize
		local c = A.body * T(0, -0.05 * B.Y, -0.46 * B.Z)
		box(ctx, "GlowTail", "a", c, Vector3.new(0.9, 0.8, 0.84), "neon")
		box(ctx, "GlowHalo", "a", c, Vector3.new(1.2, 1.12, 1.16), "glass")
	end,
}

H.moss_back = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = bk(A)
		local sizes = { 0.72, 0.55, 0.46 }
		local B = A.bodySize
		local list = {
			Vector3.new(0, B.Y / 2, -0.3 * B.Z),
			Vector3.new(-0.27 * B.X, B.Y / 2, 0.02 * B.Z),
			Vector3.new(0, B.Y / 2, 0.32 * B.Z),
		}
		Kit.sides(list, function(dir: Vector3, s: number, i: number)
			local p = Kit.surf(A.body, A.bodySize, dir)
			local d = sizes[i] * k
			local yaw = if s == 0 then 0 else 17
			box(ctx, "Moss", "a", CFrame.new(p) * A.body.Rotation * R(0, yaw, 0), Vector3.new(d, d * 0.6, d))
		end)
	end,
}

H.multi_tails = {
	post = function(ctx: Ctx, A: Anatomy)
		local t = A.tailScale
		local base = A.tailBase.Position
		-- Each brush bends upward from a dark stem. Stagger the elbows in height
		-- and depth, leaving a clear channel between the five moving tips.
		for i = -2, 2 do
			local side = math.sign(i)
			local root = base + V(i * 0.11, 0, 0) * t
			local bend, tip
			if i == 0 then
				bend = V(0, 1.55, -1.08)
				tip = V(0, 2.55, -1.18)
			elseif math.abs(i) == 1 then
				bend = V(side * 1.08, 1.01, -1.02)
				tip = V(side * 1.51, 1.91, -1.32)
			else
				bend = V(side * 1.64, 0.04, -1.11)
				tip = V(side * 2.32, 0.74, -1.56)
			end
			local joint = base + bend * t
			-- Roll the inner stems into the plane of their pink brushes. A
			-- square corner otherwise shows through the side of the bend.
			local inner = math.abs(i) == 1
			local stem = seg(ctx, "Tail", "b", root, joint, (if inner then 0.35 else 0.41) * t)
			if inner then
				stem.CFrame *= R(0, side * 7, 0)
			end
			seg(ctx, "TailTip", "a", joint, base + tip * t, 0.47 * t, "neon")
		end
	end,
}

H.mushroom_shell = {
	post = function(ctx: Ctx, A: Anatomy)
		local cf, size = A.shell or A.body, A.shellSize or A.bodySize
		local heights = { 0.62, 0.4 }
		-- Let daylight through between the tall front cap and the two younger ones.
		Kit.sides({ V(0, 1, 1.36), V(-1.63, 1, -1.32) }, function(dir: Vector3, side: number, i: number)
			local h = heights[i]
			local base = Kit.surf(cf, size, dir)
			local top = base + Vector3.new(side * 0.11, h, 0)
			seg(ctx, "MushroomStem", C.ivory, base - Vector3.new(0, 0.08, 0), top, h * 0.36)
			box(
				ctx,
				"MushroomCap",
				"a",
				CFrame.new(top + Vector3.new(0, h * 0.1, 0)) * cf.Rotation * R(0, 0, -side * 13),
				Vector3.new(h * 1.4, h * 0.5, h * 1.4)
			)
		end)
	end,
}

H.pebble_shell = {
	post = function(ctx: Ctx, A: Anatomy)
		local cf, size = A.shell or A.body, A.shellSize or A.bodySize
		-- Six interlocking stones build the shell dome. The central pair stands
		-- proud of the four darker stones sloping down to the rim.
		local top = cf * T(0, size.Y / 2, 0)
		box(ctx, "Pebble", "s", top * T(0, 0.204, 0.3), Vector3.new(0.81, 0.519, 0.92))
		box(ctx, "Pebble", ctx.pal.s:Lerp(C.white, 0.25), top * T(0, 0.104, -0.57), Vector3.new(0.73, 0.39, 0.76))
		pair(function(side: number)
			local tilt = R(0, 0, -side * 20)
			box(
				ctx,
				"Pebble",
				ctx.pal.s:Lerp(ctx.pal.a, 0.54),
				top * T(side * 0.69, 0.005, 0.48) * tilt,
				Vector3.new(0.62, 0.34, 0.96)
			)
			box(
				ctx,
				"Pebble",
				ctx.pal.s:Lerp(ctx.pal.a, 0.28),
				top * T(side * 0.71, 0.024, -0.47) * tilt,
				Vector3.new(0.63, 0.39, 0.84)
			)
		end)
	end,
}

H.crystal_shell = {
	post = function(ctx: Ctx, A: Anatomy)
		local cf, size = A.shell or A.body, A.shellSize or A.bodySize
		-- Four prisms seated in the shell. Sweep the central spire back and fan the
		-- flanks out so the sky is still visible between them on a small card.
		local top = cf * T(0, size.Y / 2, 0)
		local function prism(paint: Paint, socket: CFrame, height: number, width: number)
			local frame = socket * T(0, height * 0.31, 0) * R(0, 45, 0)
			box(ctx, "Crystal", paint, frame, Vector3.new(width, height, width), "glass")
		end
		prism("s", top * T(0, 0, -size.Z * 0.185) * R(27, 0, 0), 1.49, 0.46)
		pair(function(s: number)
			prism("a", top * T(s * size.X * 0.36, -0.15, size.Z * 0.06) * R(4, 0, -s * 56), 1.18, 0.375)
		end)
		prism("s", top * T(0, 0, size.Z * 0.29) * R(-20, 0, 0), 0.86, 0.31)
	end,
}

H.hex_shell = {
	post = function(ctx: Ctx, A: Anatomy)
		local cf, size = A.shell or A.body, A.shellSize or A.bodySize
		-- square scutes: tiles on the top and the flanks of the shell
		local widths = { 0.8, 0.55, 0.55 }
		Kit.sides(
			{ V(0, 1, 0.05), V(-0.61, 0.79, 0.37), V(-0.57, 0.78, -0.44) },
			function(d: Vector3, _s: number, i: number)
				Kit.patch(ctx, "Scute", "s", cf, size, d, widths[i], widths[i])
			end
		)
	end,
}

H.chimney_shell = {
	post = function(ctx: Ctx, A: Anatomy)
		local cf, size = A.shell or A.body, A.shellSize or A.bodySize
		-- the chimney on the middle of the back, the smoke rising straight up from it
		local base = Kit.surf(cf, size, V(0, 1, -0.2))
		box(ctx, "Chimney", "a", CFrame.new(base + Vector3.new(0, 0.38, 0)), Vector3.new(0.46, 0.95, 0.46))
		box(ctx, "ChimneyCap", "a", CFrame.new(base + Vector3.new(0, 0.88, 0)), Vector3.new(0.6, 0.12, 0.6))
		-- the puffs sit on the cap and on each other, so the smoke reads as one plume, not loose cubes
		local puffs = {
			{ at = Vector3.new(0, 1.12, 0), size = Vector3.new(0.46, 0.4, 0.46) },
			{ at = Vector3.new(0, 1.42, -0.06), size = Vector3.new(0.34, 0.3, 0.34) },
		}
		for i, puff in puffs do
			box(ctx, "Smoke", C.smoke, CFrame.new(base + puff.at) * R(0, (i - 1) * 45, 0), puff.size, "glass")
		end
		Kit.patch(ctx, "KilnDoor", C.flameO, cf, size, V(0, 0.1, 1), 0.55, 0.42, "neon")
	end,
}

H.temple_shell = {
	post = function(ctx: Ctx, A: Anatomy)
		local cf, size = A.shell or A.body, A.shellSize or A.bodySize
		local top = Kit.surf(cf, size, Vector3.yAxis)
		local y = top.Y - 0.12
		-- A wide plinth and recessed sanctuary leave a clear overhang below the gold ridge.
		for _, w in { 1.87, 1.24, 0.83 } do
			box(ctx, "TempleStep", "s", CFrame.new(top.X, y + 0.18, top.Z), Vector3.new(w, 0.36, w))
			y += 0.36
		end
		local roof = CFrame.new(top.X, y + 0.16, top.Z)
		Kit.wedge(ctx, "TempleRoof", "a", roof * T(0, 0, 0.35), Vector3.new(1.84, 0.34, 0.7), "shiny")
		Kit.wedge(ctx, "TempleRoof", "a", roof * T(0, 0, -0.35) * R(0, 180, 0), Vector3.new(1.84, 0.34, 0.7), "shiny")
		box(
			ctx,
			"TempleFinial",
			"a",
			CFrame.new(top.X, y + 0.42, top.Z) * R(0, 45, 0),
			Vector3.new(0.18, 0.26, 0.18),
			"shiny"
		)
	end,
}

H.quills = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = bk(A)
		local B = A.bodySize
		local coat = A.body * T(0, B.Y * 0.2, -B.Z * 0.04)
		local coatSize = Vector3.new(B.X * 1.08, B.Y * 0.8, B.Z * 1.04)
		Kit.mass(ctx, "QuillCoat", "a", coat, coatSize)
		-- A swept ridge and two lower flank quills break up the boxy coat in profile.
		local ridge = { V(0, 1, 0.48), V(-0.73, 0.85, 0), V(0, 1, -0.69) }
		Kit.sides(ridge, function(d: Vector3, side: number, i: number)
			local lean = V(side * 0.86, 0, if i == 3 then -1.12 else -0.55)
			Kit.spike(ctx, "Quill", "a", coat, coatSize, d, (if i == 1 then 0.61 else 0.81) * k, 0.34 * k, lean)
		end)
		pair(function(s: number)
			Kit.spike(ctx, "Quill", "a", coat, coatSize, V(s, 0.31, -0.56), 0.64 * k, 0.36 * k, V(0, 0.74, -0.98))
		end)
	end,
}

-- a grub's soft rings (blind re-check 2, 2026-12-04: wide dark bands read as an armadillo's hard
-- shell): a thin amber line across the back and the belly of each ring, standing 0.035 off them; its
-- sides stay 0.11 inside the ring's, clear of every other ring's sides
H.ring_bands = {
	post = function(ctx: Ctx, A: Anatomy)
		local paint = ctx.pal.b:Lerp(ctx.pal.a, 0.3)
		-- a ridge round the outside of each ring only, its inner end `deep` into the segment (Codex pet
		-- review 2026-12-10: bands standing out of the inner face too crowded the inside of the C, and
		-- the crystal variant showed each band as a slab right through the body)
		local deep, proud = 0.12, 0.035
		for _, sg in A.segs do
			local cf = sg.cf * CFrame.new(0, sg.size.Y / 2 + (proud - deep) / 2, 0)
			box(ctx, "RingBand", paint, cf, Vector3.new(sg.size.X - 0.22, deep + proud, 0.1))
		end
	end,
}

H.saddle_white = {
	post = function(ctx: Ctx, A: Anatomy)
		local B = A.bodySize
		band(ctx, "Saddle", "s", A.body, B, 3, 0.14 * B.Z, B.Z * 0.44, 0.03)
	end,
}

-- A pangolin's armour (Codex likeness review 2026-12-04: three flat plates read as a crocodile's
-- back; blind re-check 3, 2026-12-05: tall wedges read as a sawtooth of stacked plates; round 4
-- render: small staggered shingles read as scattered tiles): four rows of low shingles from the
-- shoulders to the rump and two more down the tail, each a wedge whose thick edge points back and
-- lies over the thin front of the row behind. A row is a broad shingle over the spine and a pair
-- draped over the top step of the flanks, so the back reads as overlapping bands and its top edges
-- as rounded.
H.scales = {
	shape = function(ctx: Ctx, A: Anatomy)
		-- a face that reads at phone size (Codex pet review 2026-12-10, cuteness 2/5: eyes about
		-- 2.5 px wide in a brown face): bigger eyes in cream frames
		ctx.flags.eyeRim = ctx.pal.s
		ctx.flags.eyeRimGrow = 0.3
		A.eyeScale *= 1.3
	end,
	post = function(ctx: Ctx, A: Anatomy)
		local B = A.bodySize
		local top = B.Y / 2
		local c = Kit.stepOf(B)
		local l = B.Z * 0.3
		local spine = ctx.pal.b:Lerp(ctx.pal.a, 0.72)
		local flank = ctx.pal.b:Lerp(ctx.pal.a, 0.32)
		for i, f in { 0.33, 0.11, -0.11, -0.33 } do
			-- the middle rows a little higher, so the back arches; neighbouring rows overlap, so they
			-- differ in width and depth (no two faces share a plane)
			local odd = i % 2 == 0
			local sink = if odd then 0.09 else 0.04
			local h = B.Y * (if math.abs(f) < 0.2 then 0.21 else 0.14) + sink - 0.04
			local z = -f * B.Z
			local half = B.X / 2 - c + (if odd then 0.1 else 0.05)
			Kit.wedge(ctx, "Scale", spine, A.body * CFrame.new(0, top + h / 2 - sink, z), Vector3.new(2 * half, h, l))
			-- the drape: hinged under the spine shingle's edge, down over the step's corner
			local x0, y0 = half - 0.1, top - sink - 0.02
			local corner = Vector2.new(B.X / 2 + 0.04, top - c - 0.03)
			local run = Vector2.new(corner.X - x0, corner.Y - y0)
			local roll = math.deg(math.atan2(-run.Y, run.X))
			local w = run.Magnitude + 0.06
			pair(function(s: number)
				local at = A.body
					* CFrame.new(s * x0, y0, z + (if odd then 0.02 else -0.02))
					* R(0, 0, -s * roll)
					* CFrame.new(s * w / 2, h * 0.4, 0)
				Kit.wedge(ctx, "Scale", flank, at, Vector3.new(w, h * 0.8, l * 0.92))
			end)
		end
		if ctx.p.tail == "thick" then
			-- two more down the tail bar (Features.tail "thick": a bar from the rump to `mid`, then a
			-- tapering tip), overhanging its sides a little like a pangolin's tail scales
			local t = A.tailScale
			local d = 0.66 * t
			local base = A.tailBase.Position
			local dir = (A.tailTip - base).Unit
			local mid = A.tailTip - dir * 0.9 * t
			local up = (Vector3.yAxis - dir * dir.Y).Unit
			local run = (mid - base).Magnitude
			for j, f in { 0.38, 0.72 } do
				local sink = if j == 2 then 0.1 else 0.04
				local h = 0.21 * t + sink - 0.04
				local mid0 = base + dir * (run * f) + up * (d / 2 + h / 2 - sink)
				Kit.wedge(
					ctx,
					"Scale",
					spine,
					CFrame.fromMatrix(mid0, up:Cross(dir), up, dir),
					Vector3.new(d + (if j == 2 then 0.02 else 0.1), h, run * 0.42)
				)
			end
		end
	end,
}

H.scales_gold = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = bk(A)
		-- On the carp the dorsal fin spans the centre of the back. Seat the entire
		-- gold patch ahead of it so the fin cannot split the scale into two slivers.
		local crown = if ctx.plan == "fish" then 1.05 else -0.05
		local dirs = { V(-0.82, 0.42, 0.2), V(-0.72, 0.58, -0.32), V(0, 1, crown) }
		for i, d in dirs do
			Kit.flankInlay(ctx, "GoldScale", C.gold, A, d, 0.36 * k * (1 - (i % 3) * 0.14))
		end
	end,
}

H.shaggy_skirt = {
	post = function(ctx: Ctx, A: Anatomy)
		local B = A.bodySize
		Kit.mass(ctx, "Skirt", "s", A.body * T(0, -B.Y * 0.18, 0), Vector3.new(B.X * 1.1, B.Y * 0.72, B.Z * 1.04))
		pair(function(s: number)
			box(
				ctx,
				"Fringe",
				"s",
				A.body * T(s * B.X * 0.28, -B.Y * 0.48, B.Z * 0.4),
				Vector3.new(B.X * 0.3, B.Y * 0.5, B.Z * 0.2)
			)
		end)
	end,
}

H.shell_split = {
	post = function(ctx: Ctx, A: Anatomy)
		local B = A.bodySize
		band(ctx, "WingSplit", "a", A.body, B, 1, 0, 0.09, 0.02)
		-- a shine on each wing case (one on a single case read as lopsided)
		Kit.sides({ V(-0.45, 1, 0.25) }, function(d: Vector3)
			Kit.patch(ctx, "ShellShine", C.shine, A.body, B, d, 0.2, 0.5, "glass")
		end)
	end,
}

H.skin_folds = {
	pre = function(ctx: Ctx)
		-- a wide pale smile under the cream-framed eyes (Codex pet review 2026-12-10, cuteness 2/5:
		-- the long brown body left the face no presence; a dark mouth would vanish on the dark head)
		ctx.flags.mouth = 0.22
		ctx.flags.mouthY = -0.9
		ctx.flags.mouthPaint = Kit.C.rim
	end,
	post = function(ctx: Ctx, A: Anatomy)
		local B = A.bodySize
		pair(function(s: number)
			-- The front fold fans up behind the cheek as a warm gill.
			-- The second trails back along the flank.
			plate(
				ctx,
				"SkinFold",
				"a",
				A.body * V(s * 0.95, 0.12, 1.63),
				A.body * V(s * 1.17, 0.38, 0.68),
				Vector3.new(s, 0, 0),
				0.32,
				0.145
			)
			plate(
				ctx,
				"SkinFold",
				"s",
				A.body * V(s * B.X * 0.5, -0.05 * B.Y, B.Z * 0.06),
				A.body * V(s * B.X * 0.5, -0.1 * B.Y, -B.Z * 0.2),
				Vector3.new(s, 0.3, 0),
				0.22,
				0.14
			)
		end)
	end,
}

H.speckles = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = bk(A)
		local tone = ctx.pal.b:Lerp(Color3.new(0, 0, 0), 0.35)
		spots(ctx, "Speckle", tone, A.body, A.bodySize, bodyDirs(6), 0.3 * k)
	end,
}

H.spiral_house = {
	post = function(ctx: Ctx, A: Anatomy)
		local B = A.bodySize
		local c = A.body * V(0, B.Y * 0.55 + 0.45, -B.Z * 0.12)
		-- a stepped tower of shrinking blocks leaning back, each tier turned to a diamond and back:
		-- a hermit's shell house
		Kit.mass(ctx, "ShellHouse", "a", CFrame.new(c) * R(6, 0, 0), Vector3.new(1.6, 1.3, 1.6))
		box(ctx, "ShellHouse", "a", CFrame.new(c + V(0, 0.62, -0.25)) * R(0, 45, 0), Vector3.new(1.05, 0.9, 1.05))
		box(ctx, "ShellHouse", "s", CFrame.new(c + V(0, 1.05, -0.42)), Vector3.new(0.56, 0.52, 0.56))
		box(ctx, "ShellMouth", "s", CFrame.new(c + V(0, -0.38, 0.66)) * R(6, 0, 0), Vector3.new(0.9, 0.5, 0.14))
	end,
}

H.spore_dots = {
	post = function(ctx: Ctx, A: Anatomy)
		local cf, size = A.shell or A.body, A.shellSize or A.bodySize
		local glow = Color3.fromHex("#E6FF9A")
		local dirs = { V(-0.95, 0.45, 0.4), V(-0.85, 0.3, -0.5), V(0, 1, -0.2) }
		spots(ctx, "Spore", glow, cf, size, dirs, 0.26, "neon")
	end,
}

H.spots = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = bk(A)
		-- `spot = "s"`: the light second colour, whatever contrasts most (the Birchling Fawn's "white
		-- birch-bark spots" came out as dark accent squares on its tan back; Codex pet review 2026-12-10)
		local paint: Paint = if ctx.p.spot == "s" then "s" else contrast(ctx, { "s", "a" })
		spots(ctx, "Spot", paint, A.body, A.bodySize, bodyDirs(6), 0.34 * k)
	end,
}

H.star_ridge = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = bk(A)
		for i, f in { 0.38, 0.14, -0.1, -0.34 } do
			Kit.spike(
				ctx,
				"Bristle",
				"a",
				A.body,
				A.bodySize,
				V(0, 1, f * 2),
				(0.48 - i * 0.04) * k,
				0.2 * k,
				V(0, 0, -0.5)
			)
		end
		for _, f in { 0.26, 0.02, -0.22 } do
			local p = Kit.surf(A.body, A.bodySize, V(0, 1, f * 2)) + Vector3.new(0, 0.42 * k, 0)
			box(ctx, "RidgeStar", C.star, CFrame.new(p) * R(45, 0, 45), Vector3.new(0.22, 0.22, 0.22) * k, "neon")
		end
	end,
}

H.star_spots = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = bk(A)
		local dirs = { V(-0.55, 0.85, 0.25), V(-0.75, 0.5, -0.3), V(0, 1, -0.4) }
		if ctx.flags.topFin then
			-- keep the spine clear of a dorsal fin: a pair further down the flanks instead
			dirs[3] = V(-0.62, 0.8, -0.5)
		end
		Kit.sides(dirs, function(d: Vector3, _s: number, i: number)
			sparkle(ctx, "StarSpot", C.star, A.body, A.bodySize, d, (0.4 - (i % 2) * 0.08) * k, "neon")
		end)
	end,
}

H.wool_puff = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = bk(A)
		local list = { V(0, 1, 0.3), V(-0.5, 0.85, -0.05), V(0, 1, -0.38), V(-0.7, 0.45, -0.05) }
		Kit.sides(list, function(d: Vector3, s: number, i: number)
			local p = Kit.surf(A.body, A.bodySize, d)
			local w = (0.66 - (i % 3) * 0.08) * k
			local yaw = if s == 0 then 45 * (i % 2) else i * 13
			box(ctx, "Wool", "s", CFrame.new(p) * A.body.Rotation * R(0, yaw, 0), Vector3.new(w, w * 0.8, w))
		end)
	end,
}

H.white_bands = {
	post = function(ctx: Ctx, A: Anatomy)
		local B = A.bodySize
		for _, f in { 0.28, 0.02, -0.24 } do
			-- "mark": the three bands are the species, so the crystal variant keeps them white and
			-- opaque (Codex pet review 2026-12-10)
			band(ctx, "Band", "s", A.body, B, 3, -f * B.Z, B.Z * 0.1, 0.03, "mark")
		end
	end,
}

-- limbs, fins, tails and wings ----------------------------------------------------------------------

H.dorsal_fin = {
	pre = function(ctx: Ctx)
		ctx.flags.dorsal = true
	end,
	post = function(ctx: Ctx, A: Anatomy)
		local k = bk(A)
		local top = Kit.surf(A.body, A.bodySize, V(0, 1, 0.05))
		local h = 0.85 * k
		Kit.wedge(
			ctx,
			"DorsalFin",
			"b",
			CFrame.new(top + Vector3.new(0, h * 0.42, 0)) * A.body.Rotation,
			Vector3.new(0.14, h, 0.9 * k)
		)
	end,
}

H.tall_fin = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = bk(A)
		local top = Kit.surf(A.body, A.bodySize, V(0, 1, 0))
		-- a third shorter than it was (size review 2026-12-04: the fin took the orca to player height)
		local h = 1.15 * k
		Kit.wedge(
			ctx,
			"TallFin",
			"b",
			CFrame.new(top + Vector3.new(0, h * 0.45, 0)) * A.body.Rotation,
			Vector3.new(0.2, h, 1.0 * k)
		)
	end,
}

-- The lantern seated in the back in front of a low dorsal fin (likeness review 2026-12-04: a lamp
-- hung out over the forehead read as an anglerfish's lure; blind re-check 2: a lamp on a rod read as
-- floating; blind re-check 3, 2026-12-05: a lamp with a cap on a bracket read as a deck on struts).
-- The glowing block is sunk into the back like a lamp set in a socket, the fin rising behind it
-- from under its back face; no cap, no bracket.
H.lantern_fin = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = bk(A)
		local B = A.bodySize
		local top = B.Y / 2
		local size = Vector3.new(0.42, 0.5, 0.42) * k
		local sink = 0.22 * k
		local lz = -0.16 * B.Z
		box(ctx, "Lantern", "a", A.body * CFrame.new(0, top + size.Y / 2 - sink, lz), size, "neon")
		-- the fin: tall at its back, its slope running forwards down into the lamp's back face
		-- low, so the back reads as a whale's and not a shark's (round 4 render)
		local fin = Vector3.new(0.2 * k, 0.36 * k, 0.9 * k)
		local fz = lz + size.Z / 2 - 0.12 * k + fin.Z / 2
		Kit.wedge(ctx, "Fin", "b", A.body * CFrame.new(0, top + fin.Y / 2 - 0.08, fz), fin)
		ctx.flags.topFin = true
	end,
}

H.leaf_tail = {
	post = function(ctx: Ctx, A: Anatomy)
		local t = A.tailScale
		local tip = A.tailTip
		local dir = (tip - A.tailBase.Position).Unit
		plate(
			ctx,
			"Leaf",
			C.leaf,
			tip - dir * 0.12,
			tip + (dir + Vector3.new(0, 0.35, 0)).Unit * 0.95 * t,
			Vector3.xAxis,
			0.46 * t,
			0.1
		)
		pair(function(s: number)
			plate(
				ctx,
				"Leaf",
				C.moss,
				tip - dir * 0.08,
				tip + (dir + Vector3.new(s * 0.5, 0.12, 0)).Unit * 0.68 * t,
				Vector3.yAxis,
				0.35 * t,
				0.1
			)
		end)
	end,
}

H.lily_hat = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = hk(A)
		-- The head already tilts. A second tilt left a gap under the rear edge.
		local top = Kit.surf(A.head, A.headSize, V(0, 1, -0.05))
		local pad = CFrame.new(top) * A.head.Rotation
		-- A broad floating leaf with raised side lobes. The bloom cups
		-- its yellow heart well above the back in the small card view.
		box(ctx, "LilyPad", C.leaf, pad, Vector3.new(2.02, 0.17, 1.51) * k)
		pair(function(s: number)
			box(
				ctx,
				"LilyLobe",
				C.leaf,
				pad * T(s * 1.1 * k, 0.065 * k, 0) * R(0, 0, s * 12),
				Vector3.new(0.79, 0.15, 1.09) * k
			)
		end)
		local flower = pad * T(0, 0.18 * k, 0.07 * k)
		box(ctx, "LilyFlower", C.pink, flower * R(0, 45, 0), Vector3.new(0.8, 0.31, 0.8) * k)
		pair(function(s: number)
			box(
				ctx,
				"LilyPetal",
				C.pink,
				flower * T(s * 0.43 * k, 0.32 * k, 0) * R(0, 0, -s * 32),
				Vector3.new(0.29, 0.87, 0.49) * k
			)
			box(
				ctx,
				"LilyPetal",
				C.pink,
				flower * T(0, 0.22 * k, s * 0.4 * k) * R(-s * 33, 0, 0),
				Vector3.new(0.43, 0.69, 0.3) * k
			)
		end)
		box(ctx, "LilyHeart", C.flameY, flower * T(0, 0.5 * k, 0), Vector3.new(0.41, 0.72, 0.41) * k)
	end,
}

H.long_fins = {
	post = function(ctx: Ctx, A: Anatomy)
		local B = A.bodySize
		pair(function(s: number)
			plate(
				ctx,
				"LongFin",
				"a",
				A.body * V(s * B.X * 0.44, -B.Y * 0.12, B.Z * 0.15),
				A.body * V(s * (B.X * 0.44 + 0.55), -B.Y * 0.3, -B.Z * 0.55),
				Vector3.yAxis,
				0.42,
				0.08,
				"glass"
			)
		end)
		local root = A.body * V(0, 0, -B.Z * 0.45)
		plate(ctx, "LongFin", "a", root, root + V(0, -0.1, -B.Z * 0.75), Vector3.xAxis, 0.64, 0.08, "glass")
	end,
}

H.mane = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = hk(A)
		local from = Kit.surf(A.head, A.headSize, V(0, 1, -0.6))
		local to = Kit.surf(A.body, A.bodySize, V(0, 1, 0.55))
		local colors = {
			Color3.fromHex("#FFB8E0"),
			Color3.fromHex("#C9B8FF"),
			Color3.fromHex("#A8E0FF"),
			Color3.fromHex("#FFE8A8"),
		}
		for i = 1, 4 do
			local p = from:Lerp(to, (i - 1) / 3) + Vector3.new(0, 0.1, 0) - A.body.LookVector * 0.05
			box(
				ctx,
				"Mane",
				colors[i],
				CFrame.new(p) * A.body.Rotation * R(-20, 0, 0),
				Vector3.new(0.6, 0.72, 0.72) * k
			)
		end
	end,
}

H.puff_spikes = {
	post = function(ctx: Ctx, A: Anatomy)
		local dirs = {
			V(0, 1, 0.15),
			V(-0.71, 0.71, 0.12),
			V(-0.93, 0.08, -0.25),
			V(-0.42, 0.58, -0.71),
			V(-0.61, -0.28, 0.58),
		}
		-- Fan the two outer spines away from the central spike.
		Kit.sides(dirs, function(d: Vector3, s: number, k: number)
			local lean = if k == 2 then V(s * 1.25, 0, 0) else Vector3.zero
			Kit.spike(ctx, "Spike", "a", A.body, A.bodySize, d, 0.45, 0.2, lean)
		end)
	end,
}

H.small_fins = {
	post = function(ctx: Ctx, A: Anatomy)
		local B = A.bodySize
		pair(function(s: number)
			local root = Kit.surf(A.body, B, V(s, -0.36, -0.46)) - V(s * 0.05, 0, 0)
			plate(ctx, "Fin", "a", root, root + V(s * 0.45, 0.15, -0.3), Vector3.new(0, 0.3, 1), 0.4, 0.1)
		end)
		local back = Kit.surf(A.body, B, V(0, 0.39, -1)) + V(0, 0, 0.05)
		plate(ctx, "TailFin", "a", back, back + V(0, 0.15, -0.6), Vector3.xAxis, 0.6, 0.1)
	end,
}

H.star_tail = {
	post = function(ctx: Ctx, A: Anatomy)
		local tip = A.tailTip
		local back = -A.body.LookVector
		-- a centre streak and a mirrored pair, each starting a little apart from the others, so
		-- they never lie flat on each other; the pair splays out clear of the centre (Codex pet
		-- review 2026-12-10: prongs 0.24 out overlapped the centre and each other, and the see-through
		-- trails doubled up into a bright block at the fork)
		local function streak(x: number, rise: number, l: number, w: number, c: Color3)
			local side = A.body.RightVector * x
			local p0 = tip + side * 0.5 + Vector3.new(0, rise, 0)
			local p1 = tip + back * l + side + Vector3.new(0, 0.35, 0)
			local part = seg(ctx, "CometTrail", c, p0, p1, w, "neon")
			part.Transparency = 0.3
			if math.abs(tip.X) > 1e-3 then
				Kit.oneSided("tail_side", { part })
			end
		end
		streak(0, 0, 1.3, 0.46, C.star)
		pair(function(s: number)
			streak(s * 0.6, 0.08, 1.8, 0.32, C.auroraC)
		end)
		box(
			ctx,
			"CometStar",
			C.star,
			CFrame.new(tip + Vector3.new(0, 0.15, 0)) * R(45, 0, 45),
			Vector3.new(0.4, 0.4, 0.4),
			"neon"
		)
	end,
}

H.sticky_toes = {
	post = function(ctx: Ctx, A: Anatomy)
		for _, f in A.feet do
			local s = if f.Position.X < 0 then -1 else 1
			box(
				ctx,
				"ToePad",
				"s",
				CFrame.new(f.Position + Vector3.new(s * 0.1, 0.06, 0) + A.body.LookVector * 0.12),
				Vector3.new(0.34, 0.12, 0.34)
			)
			box(
				ctx,
				"ToePad",
				"s",
				CFrame.new(f.Position + Vector3.new(s * 0.28, 0.06, 0) - A.body.LookVector * 0.05),
				Vector3.new(0.26, 0.11, 0.26)
			)
		end
	end,
}

H.tail_lantern = {
	post = function(ctx: Ctx, A: Anatomy)
		local tip = A.tailTip
		local top = tip + Vector3.new(0, 0.45, 0)
		local parts = {
			seg(ctx, "LanternRod", C.dark, tip, top, 0.08),
			box(ctx, "Lantern", "a", CFrame.new(top + Vector3.new(0, 0.28, 0)), Vector3.new(0.62, 0.59, 0.44), "neon"),
			box(ctx, "LanternCap", C.dark, CFrame.new(top + Vector3.new(0, 0.6, 0)), Vector3.new(0.72, 0.1, 0.53)),
		}
		-- on the tip of a tail lying to one side, the lantern goes with it
		if math.abs(tip.X) > 1e-3 then
			Kit.oneSided("tail_side", parts)
		end
	end,
}

H.toe_pads = {
	post = function(ctx: Ctx, A: Anatomy)
		-- a pad on the ground at the front tip of each foot: the limb part nearest the foot point
		-- (a foot, or a front arm that ends in the foot) sets how far forwards the toes reach
		local flat = A.body.LookVector * Vector3.new(1, 0, 1)
		local fwd = if flat.Magnitude > 1e-3 then flat.Unit else Vector3.new(0, 0, -1)
		local limbs = {}
		for _, rec in ctx.recs do
			local base = Kit.baseName(rec.part.Name)
			if base == "Foot" or base == "Arm" or base == "Leg" or base == "Shin" then
				table.insert(limbs, rec)
			end
		end
		for _, f in A.feet do
			local ground = Vector3.new(f.Position.X, 0, f.Position.Z)
			local reach = 0.32
			local best = math.huge
			local wrist: BasePart? = nil
			for _, rec in limbs do
				local at = rec.part.CFrame.Position
				local dist = (at - f.Position).Magnitude
				if dist < best then
					best = dist
					reach = (at - ground):Dot(fwd) + Kit.extent(rec, fwd)
					wrist = if Kit.baseName(rec.part.Name) == "Arm" then rec.part else nil
				end
			end
			if wrist then
				-- Centre the front pad under the angled wrist. The tip alone leaves
				-- a green corner protruding through the back and bottom of the toes.
				local tip = wrist.CFrame * Vector3.new(0, wrist.Size.Y / 2, 0)
				local centre = Vector3.new(tip.X, 0.05, tip.Z) + fwd * 0.04
				box(ctx, "ToePad", "s", CFrame.new(centre), Vector3.new(0.36, 0.22, 0.42))
				continue
			end
			box(
				ctx,
				"ToePad",
				"s",
				CFrame.new(ground + Vector3.new(0, 0.08, 0) + fwd * (reach - 0.07)),
				Vector3.new(0.28, 0.16, 0.28)
			)
		end
	end,
}

H.tusks = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = hk(A)
		pair(function(s: number)
			if ctx.plan == "seal" then
				local base = A.nose - A.head.UpVector * 0.22 * k + A.head.RightVector * s * 0.16 * k
				local tip = base
					- A.head.UpVector * 0.95 * k
					+ A.head.LookVector * 0.12 * k
					+ A.head.RightVector * s * 0.17 * k
				seg(ctx, "Tusk", "a", base, tip, 0.16 * k)
			else
				local base = A.nose
					- A.head.UpVector * 0.18 * k
					+ A.head.RightVector * s * 0.24 * k
					- A.head.LookVector * 0.14 * k
				local tip = base
					+ (A.head.UpVector * 0.42 + A.head.RightVector * s * 0.12 + A.head.LookVector * 0.08) * k
				seg(ctx, "Tusk", C.ivory, base, tip, 0.14 * k)
			end
		end)
	end,
}

H.tusks_curved = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = hk(A)
		local S = A.headSize
		pair(function(s: number)
			local base = A.head * V(s * 0.28 * S.X, -0.25 * S.Y, 0.38 * S.Z)
			local p1 = base + hoff(A, s * 0.25, -0.55, 0.45)
			local p2 = p1 + hoff(A, s * 0.2, 0.12, 0.55)
			local p3 = p2 + hoff(A, -s * 0.15, 0.5, 0.2)
			Kit.chain(ctx, "Tusk", "a", { base, p1, p2, p3 }, 0.26 * k, 0.16 * k)
		end)
	end,
}

-- Spread feathered wing pose per body plan (Kit.featherWing): shoulder `inset` in from A.wingRoot's
-- x and `lift` above it; the covert climbs `raise` degrees and sweeps `sweep` back; the feathers
-- hang `twist` degrees back from straight down; lengths are times A.wingScale.
type FeatherPose = {
	inset: number,
	lift: number,
	raise: number,
	sweep: number,
	twist: number,
	span: number,
	covert: number,
	feathers: { number },
	tip: number,
	tipOut: number,
}
local FEATHER_POSE: { [string]: FeatherPose } = {
	quad = {
		inset = 0.12,
		lift = 0,
		raise = 32,
		sweep = 30,
		twist = 40,
		span = 1.5,
		covert = 0.4,
		feathers = { 0.6, 0.85, 1.08 },
		tip = 1.18,
		tipOut = 0.6,
	},
	-- the sphinx (recipe `wingPose = "sphinx"`; likeness review 2026-12-04: wings flared off an
	-- upright torso read as a jackal's): folded back along the ribs of the lying cat like a statue's,
	-- low and swept far back. The outer feathers and the tip end near the rump (pet animation audit
	-- 2026-12-05: the tip reached behind it, and the happy wag swung the tail through it)
	sphinx = {
		inset = -0.12,
		lift = 0,
		raise = 14,
		sweep = 72,
		twist = 18,
		span = 1.5,
		covert = 0.4,
		feathers = { 0.6, 0.76, 0.8 },
		tip = 0.84,
		tipOut = 0.22,
	},
	bird = {
		inset = 0.12,
		lift = 0.05,
		raise = 32,
		sweep = 28,
		twist = 40,
		span = 1.2,
		covert = 0.34,
		feathers = { 0.45, 0.68, 0.88 },
		tip = 0.98,
		tipOut = 0.5,
	},
}

-- one spread feathered wing on each side, each its own rig group pivoting at its shoulder; flame
-- tails (the phoenix) get glowing flame feathers, the sphinx an accent covert over gold feathers
-- (its own coat colours made the wing vanish against the body)
local function featherWings(ctx: Ctx, A: Anatomy)
	local key = if type(ctx.p.wingPose) == "string" then ctx.p.wingPose else ctx.plan
	local pose = FEATHER_POSE[key] or FEATHER_POSE.quad
	-- Lift the griffin's primaries above the lion's back for a banking pose.
	local griffin = ctx.speciesId == "cinder_griffin"
	local raise = if griffin then 46 else pose.raise
	local sweep = if griffin then 24 else pose.sweep
	local w = A.wingScale
	local glowing = ctx.p.tail == "flame"
	local sitter = key == "sphinx"
	local covert: Paint = if sitter then "a" elseif griffin then "s" else "b"
	local paints: { Paint } = if glowing
		then { C.flameY, C.flameO, C.flameR }
		elseif sitter then { C.gold, "b" }
		elseif griffin then { "b", "a" }
		else { "s", "b" }
	local finish = if glowing then "neon" else nil
	local root = Vector3.new(math.abs(A.wingRoot.X) - pose.inset, A.wingRoot.Y + pose.lift, A.wingRoot.Z)
	local t = math.rad(pose.twist)
	local feathers = {}
	for i, len in pose.feathers do
		feathers[i] = len * w
	end
	pair(function(s: number)
		local frame = Kit.wingFrame(root, s, Kit.spread(raise, sweep), Vector3.new(0, -math.cos(t), math.sin(t)))
		local parts = Kit.featherWing(ctx, frame, {
			-- Only the covert enters the shoulder. Start the flight feathers
			-- beyond the flank so the inner one cannot cut through the torso.
			from = if key == "quad" then 0.5 * w elseif sitter then 0.38 * w else 0,
			span = (if griffin then 1.45 else pose.span) * w,
			covert = pose.covert * w,
			feathers = feathers,
			tip = pose.tip * w,
			tipOut = pose.tipOut * w,
		}, covert, paints, finish)
		Kit.rig(ctx, Kit.wingGroup(s), frame.Position, parts)
	end)
end

H.wings_feather = {
	pre = function(ctx: Ctx)
		ctx.flags.wings = true
	end,
	post = featherWings,
}

H.wings_bat = {
	pre = function(ctx: Ctx)
		ctx.flags.wings = true
	end,
	post = function(ctx: Ctx, A: Anatomy)
		Kit.batWings(ctx, A, true)
	end,
}

H.wings_cap = {
	pre = function(ctx: Ctx)
		ctx.flags.wings = true
	end,
	post = function(ctx: Ctx, A: Anatomy)
		-- Two spotted fans open from the shoulders. Broad ivory gills carry
		-- the whole arch, with a short stalk underneath each cap.
		local w = A.wingScale
		local root = Vector3.new(math.abs(A.wingRoot.X) - 0.12, A.wingRoot.Y, A.wingRoot.Z)
		local t = math.rad(23)
		pair(function(s: number)
			local frame = Kit.wingFrame(root, s, Kit.spread(13, 29), Vector3.new(0, -math.cos(t), math.sin(t)))
			local arm = frame * R(0, 0, 21)
			local parts = {
				Kit.wingBox(ctx, "WingArm", C.ivory, arm, -0.08 * w, 1.05 * w, -0.12 * w, 0.12 * w, Kit.WING_BONE),
				Kit.wingBox(ctx, "WingCovert", C.ivory, frame, 0.52 * w, 2.03 * w, 0.21 * w, 0.41 * w, Kit.WING_STRUT),
				Kit.wingBox(ctx, "WingSkin", "a", frame, 0.4 * w, 2.16 * w, 0.34 * w, 0.67 * w, Kit.WING_PANEL),
				Kit.wingBox(ctx, "WingSkin", "a", frame, 0.86 * w, 1.7 * w, 0.67 * w, 1.29 * w, Kit.WING_PANEL),
				Kit.wingTri(ctx, "WingSkin", "a", frame, 0.86 * w, 0.67 * w, -0.46 * w, 0.62 * w, Kit.WING_PANEL),
				Kit.wingTri(ctx, "WingSkin", "a", frame, 1.7 * w, 0.67 * w, 0.46 * w, 0.62 * w, Kit.WING_PANEL),
				Kit.wingBox(ctx, "CapSpot", C.ivory, frame, 0.86 * w, 1.16 * w, 0.78 * w, 1.08 * w, 0.16),
				Kit.wingBox(ctx, "CapSpot", C.ivory, frame, 1.48 * w, 1.7 * w, 0.53 * w, 0.75 * w, 0.16),
			}
			Kit.rig(ctx, Kit.wingGroup(s), frame.Position, parts)

			-- Matching young mushrooms grow where a drake has pointed horns.
			local k = hk(A)
			local base = headPoint(A, s * 0.43, 0.86, -0.1)
			local bud = CFrame.new(base) * A.head.Rotation * R(-12, 0, -s * 14)
			box(ctx, "Horn", C.ivory, bud * T(0, 0.18 * k, 0), Vector3.new(0.22, 0.48, 0.22) * k)
			Kit.mass(ctx, "MushroomCap", "a", bud * T(0, 0.44 * k, 0), Vector3.new(0.61, 0.34, 0.58) * k)
		end)
	end,
}

-- A seraph's six wings, three a side (owner report 2026-12-04: the old fan of six blades crossed in
-- a pile; blind re-check 3, 2026-12-05: three feathered tiers stacked at one angle read as a sawtooth
-- of plates). Three clean blades a side fanned out from the shoulder like a hand fan: one raised up
-- behind the head, one out to the side, one down past the hip. All three lie in one plane, swept back
-- from the flank, each with its own root down the flank so no two overlap; each blade is a straight
-- leading edge with a broad inner panel and a pointed tip (a box and a wedge edge to edge), gold
-- against the white body ("six golden wings").
type FanBlade = {
	v: number, -- root up the flank from the shoulder, a share of the body height
	deg: number, -- the leading edge's angle up from level in the fan plane
	span: number,
	chord: number,
}
-- the low blade ends above the talons' soles (pet animation audit 2026-12-05: at -34 degrees and span
-- 1.3 its tip was the owl's lowest point, so it stood on the blade with its feet in the air and
-- floated whenever the wings lifted); its root stays put (higher, it overlapped the middle blade)
local SIX_FAN: { FanBlade } = {
	{ v = 0.24, deg = 62, span = 1.55, chord = 0.62 },
	{ v = -0.02, deg = 14, span = 1.75, chord = 0.62 },
	{ v = -0.28, deg = -30, span = 0.9, chord = 0.42 },
}
local SIX_SWEEP = 36

H.six_wings = {
	pre = function(ctx: Ctx)
		ctx.flags.wings = true
	end,
	post = function(ctx: Ctx, A: Anatomy)
		local w = A.wingScale
		local B = A.bodySize
		-- the fan plane (right side): out and swept back, and straight up
		local out = Kit.spread(0, SIX_SWEEP)
		local up = Vector3.yAxis
		local shoulder = A.body * Vector3.new(B.X / 2 - 0.12, B.Y * 0.18, B.Z * 0.3)
		pair(function(s: number)
			local parts = {}
			local pivot = Vector3.zero
			for i, e in SIX_FAN do
				local a = math.rad(e.deg)
				local along = out * math.cos(a) + up * math.sin(a)
				local hang = out * math.sin(a) - up * math.cos(a)
				local frame = Kit.wingFrame(shoulder + up * (e.v * B.Y), s, along, hang)
				local span, chord = e.span * w, e.chord * w
				local inner = span * 0.5
				table.insert(parts, Kit.wingBox(ctx, "Feather", C.gold, frame, 0, inner, -chord, 0, 0.12, "shiny"))
				table.insert(
					parts,
					Kit.wingTri(ctx, "Feather", C.gold, frame, inner, 0, span - inner, -chord, 0.12, "shiny")
				)
				if i == 1 then
					pivot = frame.Position
				end
			end
			-- one group a side: the three wings flap together about the top wing's shoulder
			Kit.rig(ctx, Kit.wingGroup(s), pivot, parts)
		end)
	end,
}

-- A glider's membrane (Codex likeness review 2026-12-04: flank plates ending short of the paws read
-- as a puppy; blind re-check 3, 2026-12-05: a plate on the flank of a standing glider read as a
-- panel laid over the torso). The plan's `glide` pose spreads the four legs flat to paws at the
-- corners; each side is one tapering skin flap from the flank out to the line from the wrist to the
-- ankle, the forelegs and hind legs along its front and back edges: a Wedge, thick where it leaves
-- the flank and thin at its outer edge, its underside one plane. Bigger eyes (a glider's are huge).
H.glide_membrane = {
	shape = function(_ctx: Ctx, A: Anatomy)
		A.eyeScale *= 1.22
	end,
	post = function(ctx: Ctx, A: Anatomy)
		local B = A.bodySize
		local by = A.body.Position.Y
		pair(function(s: number)
			local reach, front, n = 0, 0, 0
			for _, f in A.feet do
				if (f.Position.X < 0) == (s < 0) then
					reach += math.abs(f.Position.X)
					front = math.max(front, math.abs(f.Position.Z))
					n += 1
				end
			end
			reach /= math.max(n, 1)
			-- underside from high on the flank (inside the body) down to the paws' line, just above
			-- them, steep enough to show from the side as a skin between the legs (round 4 render: a
			-- flap from low on the flank lay flat and hid between the legs)
			local flank = Vector3.new(s * (B.X * 0.5 - 0.12), by + B.Y * 0.22, 0)
			local outer = Vector3.new(s * reach, 0.17, 0)
			local o = (outer - flank).Unit
			local up = (Vector3.yAxis - o * o.Y).Unit
			local thick = 0.3
			local len = (outer - flank).Magnitude
			local at = (flank + outer) / 2 + up * (thick / 2)
			local cf = CFrame.fromMatrix(at, up:Cross(-o), up, -o)
			local skin = ctx.pal.b:Lerp(ctx.pal.s, 0.42)
			Kit.wedge(ctx, "Membrane", skin, cf, Vector3.new(2 * front, thick, len))
		end)
	end,
}

H.dots = {
	post = function(ctx: Ctx, A: Anatomy)
		Kit.sides(leftJoints(A), function(j: Vector3)
			box(ctx, "Dot", "s", CFrame.new(j) * R(0, 45, 0), Vector3.new(0.28, 0.2, 0.28))
		end)
	end,
}

H.suckers = {
	post = function(ctx: Ctx, A: Anatomy)
		local tips = {}
		for _, rec in ctx.recs do
			if Kit.baseName(rec.part.Name) == "ArmTip" then
				table.insert(tips, rec.part)
			end
		end
		Kit.sides(leftJoints(A), function(j: Vector3)
			local out = Vector3.new(j.X, 0, j.Z).Unit
			-- a flat pad on the face of the curled tip that looks most out and down, so it lies on one
			-- face (Codex pet review 2026-12-10: an upright pad crossing the tip's slanted faces showed
			-- as slivers from below); an upright pad where the joint has no arm tip
			local tip: BasePart? = nil
			for _, part in tips do
				local d = (part.CFrame.Position - j).Magnitude
				if not tip or d < ((tip :: BasePart).CFrame.Position - j).Magnitude then
					tip = part
				end
			end
			if not tip then
				box(ctx, "Sucker", "a", Kit.facing(j, out, Vector3.yAxis), Vector3.new(0.2, 0.2, 0.12))
				return
			end
			local cf, size = tip.CFrame, tip.Size
			local want = (out - Vector3.yAxis).Unit
			local n, half = cf.XVector, size.X / 2
			for _, c in { { axis = cf.XVector, half = size.X / 2 }, { axis = cf.ZVector, half = size.Z / 2 } } do
				for _, sgn in { 1, -1 } do
					local v = c.axis * sgn
					if v:Dot(want) > n:Dot(want) then
						n, half = v, c.half
					end
				end
			end
			local at = Kit.facing(cf.Position + n * (half + 0.02), n, cf.YVector)
			box(ctx, "Sucker", "a", at, Vector3.new(0.2, 0.2, 0.08))
		end)
	end,
}

H.drill_horn = {
	post = function(ctx: Ctx, A: Anatomy)
		-- the drill grows from the crown, leaning forwards, so it never stands in front of an eye:
		-- three square tiers, each narrower and turned further, then a small tip
		local k = hk(A) * 1.2
		local dir = (A.head.LookVector * 0.55 + A.head.UpVector).Unit
		local base = headPoint(A, 0, 0.9, 0.35) - dir * (0.14 * k)
		local d, len = { 0.52, 0.4, 0.28 }, 0.34 * k
		for i = 1, 3 do
			local a = base + dir * len * (i - 1)
			-- tiers turn square and diamond in turn (a twist one way cannot mirror)
			local cf = Kit.alongY(a + dir * len * 0.5, dir) * R(0, (i % 2) * 45, 0)
			box(
				ctx,
				"Drill",
				if i % 2 == 1 then "a" else C.stone,
				cf,
				Vector3.new(d[i] * k, len * 1.05, d[i] * k),
				"shiny"
			)
		end
		box(
			ctx,
			"DrillTip",
			"a",
			Kit.alongY(base + dir * len * 3.1, dir) * R(0, 45, 0),
			Vector3.new(0.14, 0.28, 0.14) * k,
			"shiny"
		)
	end,
}

H.eye_spots = {
	post = function(ctx: Ctx, A: Anatomy)
		-- a ring in the accent round a white centre, or round a body-coloured one when the accent is
		-- pale (moth polish 2026-12-09: the Night Moth's pale rings on dusky wings)
		local centre: Kit.Paint = if Kit.lum(ctx.pal.a) > 0.5 then "b" else C.white
		for _, w in A.wingFrames do
			local s = if w.cf.Position.X < 0 then -1 else 1
			local at = w.cf * CFrame.new(s * 0.32, w.size.Y * 0.5, 0.05)
			-- the markings move with their wing (rig group)
			Kit.join(Kit.wingGroup(s), {
				box(ctx, "WingEyeSpot", "a", at, Vector3.new(0.72, 0.06, 0.72)),
				box(ctx, "WingEyeSpot", centre, at * CFrame.new(0, 0.05, 0), Vector3.new(0.34, 0.06, 0.34)),
			})
		end
	end,
}

-- Star constellations set into the forewings (blind re-check 3, 2026-12-05: stars and lines lying
-- on the wings read as raised slabs; round 4 render: bars through the wing still read as slabs):
-- four small squares through each forewing, 0.04 proud of both faces, like dots of light in it.
H.constellation_wings = {
	post = function(ctx: Ctx, A: Anatomy)
		for _, w in A.wingFrames do
			local s = if w.cf.Position.X < 0 then -1 else 1
			local hx, hz = w.size.X / 2, w.size.Z / 2
			-- shares of the panel's half extents: x out along the span, z across the chord
			local pts = {
				Vector3.new(s * -0.6, 0, -0.15),
				Vector3.new(s * -0.15, 0, 0.45),
				Vector3.new(s * 0.2, 0, -0.3),
				Vector3.new(s * 0.55, 0, -0.45),
			}
			local marks = {}
			for i, q in pts do
				local a = 0.24 * (1.12 - (i % 3) * 0.12)
				-- a star on a bent wing's outer half rides its fold (Plans.insect, luna)
				local fold = if w.fold and q.X * s > 0 then w.fold else CFrame.identity
				table.insert(
					marks,
					box(
						ctx,
						"WingStar",
						C.star,
						w.cf * fold * CFrame.new(q.X * hx, 0, q.Z * hz),
						Vector3.new(a, w.size.Y + 0.08, a),
						"neon"
					)
				)
			end
			Kit.join(Kit.wingGroup(s), marks)
		end
	end,
}

H.curl_mane = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = hk(A)
		-- a ring of square curls around the face: one on top and three down each side
		local list = { V(0, 1, -0.25) }
		for _, deg in { 130, 170, 220 } do
			local a = math.rad(deg)
			table.insert(list, V(math.cos(a), math.sin(a), -0.25))
		end
		Kit.sides(list, function(d: Vector3, s: number, i: number)
			local p = Kit.surf(A.head, A.headSize, d) - A.head.LookVector * 0.08 * k
			local w = (0.58 - (i % 3) * 0.06) * k
			local roll = if s == 0 then 0 else -s * i * 11
			box(ctx, "ManeCurl", "a", CFrame.new(p) * A.head.Rotation * R(0, 0, roll), Vector3.new(w, w, w * 0.85))
		end)
	end,
}

H.crescent_back = {
	post = function(ctx: Ctx, A: Anatomy)
		local B = A.bodySize
		-- The lower horn touches the back. The bow rises past the shoulder,
		-- opening toward the ears on the visible side of the rabbit.
		local r = 1.54 * bk(A)
		local c = A.body * V(0.22, B.Y * 0.24, -B.Z * 0.57)
		local pts = {}
		for _, deg in { 86, 44, 2, -40, -82 } do
			local a = math.rad(deg)
			table.insert(pts, c + A.body.RightVector * math.cos(a) * r + Vector3.new(0, math.sin(a) * r, 0))
		end
		local parts = {}
		for i = 1, 4 do
			table.insert(
				parts,
				seg(ctx, "Crescent", C.gold, pts[i], pts[i + 1], (if i == 2 or i == 3 then 0.46 else 0.24) * bk(A), nil)
			)
		end
		Kit.oneSided("crescent", parts)
	end,
}

-- Spec rev 148 (BST-00, docs/notes/BESTIARY-148.md §8): each art batch keeps its new fx in its own
-- module, so parallel batches never edit one file. Each module returns { [fx id]: Handler }; an id
-- defined here or in another module is refused.
local FAMILY_FX: { { [string]: Handler } } = {
	require(script.Parent.FxSlime), -- batch A (BST-01)
	require(script.Parent.FxConstruct), -- batch B1 (BST-02)
	require(script.Parent.FxGolem), -- batch B2 (BST-04)
	require(script.Parent.FxHallow), -- batch C (BST-03)
	require(script.Parent.FxSpirit), -- batch D (BST-05)
	require(script.Parent.FxCritter), -- batch E (BST-06)
}
for _, handlers in FAMILY_FX do
	for id, h in handlers do
		assert(H[id] == nil, `PetParts/Fx: fx id "{id}" is defined twice`)
		H[id] = h
	end
end

Fx.LIST = (function(): { string }
	local out = {}
	for id in H do
		table.insert(out, id)
	end
	table.sort(out)
	return out
end)()

return Fx
