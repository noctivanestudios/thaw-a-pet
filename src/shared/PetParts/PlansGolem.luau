--!strict
-- Body plan `golem` (spec rev 148 batch B2, BST-04; docs/notes/BESTIARY-148.md §3): upright, a stepped
-- torso with a small head block on it, shoulder blocks, two arm bars (`Arm` rig groups) ending in big
-- square fists near the ground (a knuckle stance), two short thick legs (`Leg`) and feet (Cobble Golem,
-- Ironclad Golem, Radiant Sentinel). Animation family heavy (Logic/PetAnim), default archetype Heavy
-- (Config/Archetypes). PetParts/Plans loads every plan this table holds and refuses an id it already has.
--
-- Recipe (`p`, every value optional, 1 = the Cobble Golem's stout build):
--   bw, bh, bd   torso width, height, depth          tb     the torso's step share (Kit.BEVEL)
--   waist        a narrower waist block under the chest, this share of the torso height (0: none)
--   hs, hw, hh   head size, width, height             es     eye size (A.eyeScale; `eye` is the
--                                                           one-eyed flag of the bat plan)
--   ll, lw       leg length, thickness                sh     shoulder size
--   aw           arm thickness                        fist   fist size
--   shH, shStep  shoulder height; its step share (0: a plain block)
--   hand         "open": big gentle open hands (a palm facing forwards over two fingers) hanging a
--                little off the ground
--   fistPaint    the fists' paint (default "b"); fistLift: fists (or open hands) held this far off
--                the ground
--   ws           the waist block's step share (default 0.1; 0: a plain block)
-- Paints: torso, head and fists "b"; shoulders and feet "s" (the darker stone or iron). What makes each
-- species (seams, the furnace, the helm, crystals) comes from its fx in PetParts/FxGolem, placed on the
-- frames the plan records in ctx.flags.golem.
--
-- Rig (Logic/PetRig): the torso is `Body` (a stepped mass) and the waist `Belly`, the body group; each
-- arm bar `Arm` hangs from inside its shoulder block, which is sunk deeper into the torso than the arm
-- is into it, so the shoulder rides the body and the arm (with its fist, which only it touches) swings
-- under it; the arm's pivot is its point nearest the torso's centre. Legs are `Leg` posts on `Foot`
-- blocks, set into the torso's underside, clear of the fists.

local Kit = require(script.Parent.Kit)

type Ctx = Kit.Ctx
type Anatomy = Kit.Anatomy

local V, T = Kit.V, Kit.T
local box, mass, pair, seg = Kit.box, Kit.mass, Kit.pair, Kit.seg

local plans: { [string]: Kit.PlanFn } = {}

local function num(v: any, d: number): number
	return if type(v) == "number" then v else d
end

-- What the fx of PetParts/FxGolem build on: every frame in pet space, studs before the recipe scale.
-- The left limb pieces are recorded (x < 0); the right ones are their mirror images (Kit.mirror).
export type Golem = {
	torso: CFrame,
	torsoSize: Vector3,
	torsoStep: number, -- the torso mass's step (Kit.stepOf with its bevel)
	torsoBevel: number, -- the torso mass's step share (for Kit.face on it)
	waist: CFrame?,
	waistSize: Vector3?,
	shoulder: CFrame, -- left shoulder block
	shoulderSize: Vector3,
	armTop: Vector3, -- left arm bar: where it leaves the shoulder's underside
	armBottom: Vector3, -- ... and where it enters the fist's top
	arm: number, -- the bar's side
	fist: CFrame, -- left fist (or open hand)
	fistSize: Vector3,
	hip: Vector3, -- left leg: where it leaves the torso's (or waist's) underside
	ankle: Vector3, -- ... and where it enters the foot's top
	leg: Vector3, -- the leg post's size
	foot: CFrame, -- left foot
	footSize: Vector3,
	head: CFrame,
	headSize: Vector3,
}

plans.golem = function(ctx: Ctx, A: Anatomy)
	local p = ctx.p
	local bw, bh, bd = num(p.bw, 1), num(p.bh, 1), num(p.bd, 1)
	local hs = num(p.hs, 1)
	local W, H, D = 1.7 * bw, 1.45 * bh, 1.35 * bd
	local tb = num(p.tb, Kit.BEVEL)

	-- legs and feet: short thick posts under the torso on blocky feet reaching a little forwards
	local lw = 0.5 * num(p.lw, 1)
	local footH = 0.22
	local legH = 0.42 * num(p.ll, 1)
	local yb = footH + legH -- the underside of the torso (or the waist)
	local waistShare = num(p.waist, 0)
	local waistH = H * waistShare
	local hipW = if waistShare > 0 then W * 0.7 else W
	local footSize = Vector3.new(lw + 0.14, footH, lw * 1.1 + 0.28)
	-- the legs under the hips, the two feet apart
	local hipX = math.max(math.min(hipW * 0.24, hipW / 2 - lw / 2 - 0.08), footSize.X / 2 + 0.06)
	local footF = 0.1
	local legTop = yb + 0.24
	pair(function(s: number)
		box(ctx, "Foot", "s", T(s * hipX, footH / 2, footF), footSize)
		Kit.post(ctx, "Leg", "b", s * hipX, 0, footH - 0.06, legTop, lw, lw * 1.1)
		table.insert(A.feet, T(s * hipX, 0, footF))
	end)
	local footOuter = hipX + footSize.X / 2

	-- the torso: an optional waist block, then the chest (the Body mass)
	local waist: CFrame?, waistSize: Vector3? = nil, nil
	local chestY0 = yb
	if waistShare > 0 then
		local ws = Vector3.new(hipW, waistH + 0.2, D * 0.84)
		local wc = T(0, yb + ws.Y / 2, 0)
		mass(ctx, "Belly", "b", wc, ws, nil, num(p.ws, 0.1))
		waist, waistSize = wc, ws
		chestY0 = yb + waistH
	end
	local by = chestY0 + H / 2
	local body = T(0, by, 0)
	local size = Vector3.new(W, H, D)
	mass(ctx, "Body", "b", body, size, nil, tb)
	local step = Kit.stepOf(size, tb)
	local top = by + H / 2

	-- shoulders, arms and fists. The arm hangs clear of the torso's side; the fist clears the foot and
	-- stays out from under the torso's lower step
	local aw = 0.42 * num(p.aw, 1)
	local fk = num(p.fist, 1)
	local open = p.hand == "open"
	-- an open hand: a palm facing forwards over two short fingers (the whole hand's box)
	local palm = Vector3.new(0.7, 0.5, 0.5) * fk
	local fingerH = 0.28 * fk
	local fistSize = if open
		then Vector3.new(palm.X, palm.Y + fingerH - 0.04, palm.Z)
		else Vector3.new(0.72 * fk, 0.6 * fk, 0.78 * fk)
	local lift = num(p.fistLift, if open then 0.16 else 0)
	local fistPaint = if type(p.fistPaint) == "string" then p.fistPaint else "b"
	local ax = math.max(W / 2 + aw / 2 + 0.07, footOuter + 0.09 + fistSize.X / 2)
	local fistTop = lift + fistSize.Y
	-- a fist under the torso's slab (inside its width) must stay under the slab's bottom
	local slabBottom = chestY0 + step
	if fistTop > slabBottom - 0.04 then
		ax = math.max(ax, W / 2 + fistSize.X / 2 + 0.06)
	end
	local sk = num(p.sh, 1)
	local shSize = Vector3.new(0, 0.56 * sk * num(p.shH, 1), math.min(D * 0.72 * sk, D - 2 * step + 0.2))
	local shOuter = ax + aw / 2 + 0.1 * sk
	local shInner = W / 2 - 0.36
	shSize = Vector3.new(shOuter - shInner, shSize.Y, shSize.Z)
	local shY = top - shSize.Y / 2 + 0.06 * sk
	local armF = 0.04
	local shoulderCf = T(-((shOuter + shInner) / 2), shY, armF)
	local armTop = V(-ax, shY - shSize.Y / 2, armF)
	local armBottom = V(-ax, fistTop, armF)
	local fistCf = T(-ax, lift + fistSize.Y / 2, armF + 0.06)
	-- The iron pauldrons meet inside the solid torso. Keep their inner faces for glass.
	local yoke = ctx.speciesId == "ironclad_golem" and not ctx.flags.translucentBody
	if yoke then
		box(ctx, "Shoulder", "s", T(0, shY, armF), Vector3.new(2 * shOuter, shSize.Y, shSize.Z))
	end
	pair(function(s: number)
		if not yoke then
			-- `shStep`: a rounded (stepped) shoulder stone instead of a plain block
			mass(ctx, "Shoulder", "s", T(s * ((shOuter + shInner) / 2), shY, armF), shSize, nil, num(p.shStep, 0))
		end
		-- the bar's top end 0.16 inside the shoulder (less than the shoulder is sunk into the torso)
		seg(
			ctx,
			"Arm",
			"b",
			V(s * ax, shY - shSize.Y / 2 + 0.16 - aw * 0.2, armF),
			V(s * ax, fistTop - 0.12 + aw * 0.2, armF),
			aw
		)
		if open then
			-- a big gentle hand hanging at its side, the palm facing forwards: the palm block and two
			-- short fingers under it, a gap between them
			local palmY = lift + fingerH - 0.04 + palm.Y / 2
			box(ctx, "Hand", fistPaint, T(s * ax, palmY, armF + 0.06), palm)
			local fw = palm.X * 0.4
			for _, k in { -1, 1 } do
				box(
					ctx,
					"Finger",
					fistPaint,
					T(s * (ax + k * (palm.X / 2 - fw / 2 - 0.04)), lift + fingerH / 2, armF + 0.06),
					Vector3.new(fw, fingerH, palm.Z * 0.9)
				)
			end
		else
			box(ctx, "Fist", fistPaint, T(s * ax, lift + fistSize.Y / 2, armF + 0.06), fistSize)
		end
	end)

	-- the head: a small stepped cube sitting on the torso's top, a little forwards; the eyes sit high
	-- on its face so a smile fits under them
	local hsz = Vector3.new(1.0 * num(p.hw, 1), 1.0 * num(p.hh, 1), 0.95) * hs
	local hy = top + hsz.Y / 2 - 0.12
	local head = T(0, hy, D * 0.06)
	mass(ctx, "Head", "b", head, hsz)

	local g: Golem = {
		torso = body,
		torsoSize = size,
		torsoStep = step,
		torsoBevel = tb,
		waist = waist,
		waistSize = waistSize,
		shoulder = shoulderCf,
		shoulderSize = shSize,
		armTop = armTop,
		armBottom = armBottom,
		arm = aw,
		fist = fistCf,
		fistSize = fistSize,
		hip = V(-hipX, yb, 0),
		ankle = V(-hipX, footH, 0),
		leg = Vector3.new(lw, legTop - footH + 0.06, lw * 1.1),
		foot = T(-hipX, footH / 2, footF),
		footSize = footSize,
		head = head,
		headSize = hsz,
	}
	ctx.flags.golem = g

	A.body = body
	A.bodySize = size
	A.segs = { { cf = body, size = size } }
	A.head = head
	A.headSize = hsz
	A.tailBase = T(0, chestY0 + H * 0.25, -D / 2)
	A.tailScale = 0.8
	A.tailMode = "air"
	A.tailTip = A.tailBase.Position
	A.neck = T(0, top, D * 0.06)
	A.neckR = hsz.X * 0.4
	A.hold = V(0, by - H * 0.15, D / 2 + 0.3)
	A.wingRoot = V(W * 0.36, by + H * 0.3, -D * 0.3)
	A.wingScale = 0.9
	A.size = math.max(top + hsz.Y, 2 * (ax + fistSize.X / 2))
	A.eyeScale = num(p.es, 1.2)
	A.eyeSpread = 0.5
	A.eyeY = 0.3
	A.defaults = { ears = "none", tail = "none", snout = "none" }
	ctx.flags.mouth = ctx.flags.mouth or 0.42
	ctx.flags.mouthY = ctx.flags.mouthY or -0.62
end

return plans
