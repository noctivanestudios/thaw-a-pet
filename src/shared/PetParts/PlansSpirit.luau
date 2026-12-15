--!strict
-- Body plan `spirit` (spec rev 148 batch D, BST-05; docs/notes/BESTIARY-148.md §3,
-- docs/notes/BESTIARY-148-D.md): form `wisp` (Will-o'-Wisp), no legs. A little flame spirit floating
-- on its tail: the pale body block with the face, its underside and its top each sloped on all four
-- sides (a rounded drop, not a box with a gable roof), the top slope low; out of its top one glowing
-- flame leaning back like a teardrop, a wide wedge as wide as the top rising to the back and a
-- narrower wedge tip leaning back from there; a deep-teal tail curling out to the pet's right to a big
-- glowing tip on the ground beside the body (so the model connects and rests on its floor; the curl
-- is one-sided, `tail_side`). Recipe colours: `b`
-- the pale flame, `s` the deeper edge (the tail), `a` the glow. Glow is kept modest so the shape
-- stays readable (BESTIARY-148 §8: a white glow cloud lost a batch's leaves; dev round: a glowing
-- pale core read as a white cream cone): the body is matte, only the flame and the tail tip glow, in
-- a saturated teal that stays teal under bloom. Animation family flyer (a legless floater:
-- Logic/PetAnim; R28's 1.6-stud limit holds), default archetype Blinker (Config/Archetypes).
-- PetParts/Plans loads every plan this table holds and refuses an id it already has.

local Kit = require(script.Parent.Kit)

type Ctx = Kit.Ctx
type Anatomy = Kit.Anatomy

local T, R = Kit.T, Kit.R
local box = Kit.box

local plans: { [string]: Kit.PlanFn } = {}

local function num(v: any, d: number): number
	return if type(v) == "number" then v else d
end

-- a wedge whose slope faces out to side `s` (and up, or down when `under`): local X runs along the
-- depth, Y up, Z across (`run`); its upright full face looks in to the middle
local function sideWedge(s: number, under: boolean?): CFrame
	local turn = R(0, -s * 90, 0)
	return if under then turn * CFrame.Angles(0, 0, math.pi) else turn
end

-- a wedge whose slope faces forwards (`f` 1) or backwards (`f` -1), up or (`under`) down
local function endWedge(f: number, under: boolean?): CFrame
	local turn = if f > 0 then CFrame.identity else R(0, 180, 0)
	return if under then turn * CFrame.Angles(0, 0, math.pi) else turn
end

-- four slopes round a box's top (or, `under`, its underside) rising from its edges to a middle
-- rectangle `inner` (width, depth): the side slopes run the middle's depth, the end slopes its width,
-- so they never cross (crossing slopes leave a valley); the corners between them stay a low step
local function hipSlopes(
	ctx: Ctx,
	at: number,
	outer: Vector2,
	inner: Vector2,
	h: number,
	paint: Kit.Paint,
	finish: Kit.Finish,
	name: string?,
	under: boolean?
)
	local n = name or "BodySlope"
	local dir = if under then -1 else 1
	local y = at + dir * h / 2
	Kit.pair(function(s: number)
		local run = (outer.X - inner.X) / 2
		local cf = T(s * (inner.X / 2 + run / 2), y, 0) * sideWedge(s, under)
		Kit.wedge(ctx, n, paint, cf, Vector3.new(inner.Y, h, run), finish)
	end)
	for _, f in { 1, -1 } do
		local run = (outer.Y - inner.Y) / 2
		local cf = T(0, y, f * (inner.Y / 2 + run / 2)) * endWedge(f, under)
		Kit.wedge(ctx, n, paint, cf, Vector3.new(inner.X, h, run), finish)
	end
end

local function wisp(ctx: Ctx, A: Anatomy)
	local p = ctx.p
	local bw, bh = num(p.bw, 1), num(p.bh, 1)
	-- the body: one block with the face on its front wall, its underside and its top each sloped on
	-- all four sides (review round 5: slopes on two sides only made a gable roof, a milk carton or a
	-- house, and two wedges under it read as stubby feet)
	local W, HB, D = 1.6 * bw, 1.16 * bh, 1.36 * bw
	local y0 = 1.1 -- the walls' foot
	local body = T(0, y0 + HB / 2, 0)
	local size = Vector3.new(W, HB, D)
	box(ctx, "Body", "b", body, size)
	local outer = Vector2.new(W, D)
	-- the underside narrows into a flat bottom the tail hangs from
	local under = Vector2.new(0.84 * bw, 0.72 * bw)
	local hb = 0.3
	hipSlopes(ctx, y0, outer, under, hb, "b", nil, "BodySlope", true)
	box(ctx, "BodySlope", "b", T(0, y0 - hb / 2, 0), Vector3.new(under.X, hb, under.Y))
	-- the tail: a deep-teal block under the bottom, then two narrower ones lower down sweeping out to
	-- the pet's right and a big glowing tip on the ground beside the body, curling a little forwards,
	-- like a ghost's tail; it reaches out past the body's side on the card camera's side, so it shows
	-- there (reviews round 5 and 6: a tail under the body hid in the card view, and a short one read
	-- as a stubby foot). The curl is one-sided (`tail_side`)
	local yb = y0 - hb
	local t1 = Vector3.new(0.6, 0.34, 0.56)
	local t1y = yb + 0.04 - t1.Y / 2
	box(ctx, "WispTail", "s", T(0, t1y, -0.1), t1)
	local c2 = box(ctx, "WispTail", "s", CFrame.new(0.42, t1y - 0.22, 0.3) * R(0, -28, 0), Vector3.new(0.6, 0.3, 0.46))
	local c3 = box(ctx, "WispTail", "s", CFrame.new(0.84, t1y - 0.38, 0.34) * R(0, -5, 0), Vector3.new(0.56, 0.28, 0.4))
	local tip = Vector3.new(0.46, 0.42, 0.46)
	local tipAt = Vector3.new(1.2, tip.Y / 2 + 0.01, 0.24)
	local c4 = box(ctx, "WispTail", "a", CFrame.new(tipAt) * R(0, 20, 0), tip, "neon")
	Kit.oneSided("tail_side", { c2, c3, c4 })
	-- the shoulders: a low slope on all four sides into the flame's foot (review round 6: tall pale
	-- slopes under the flame read as a roof with a ledge)
	local top = y0 + HB
	local m1 = Vector2.new(1.2 * bw, 1.0 * bw)
	local h1 = 0.2
	hipSlopes(ctx, top, outer, m1, h1, "b")
	-- the flame: one teardrop leaning back, no flat tiers (review round 6: stacked tiers read as
	-- soft-serve or a pine tree). Its foot fills the top between the slopes; a wide wedge as wide as
	-- the top rises from the front edge to the back, and a narrower tip wedge leans back from its
	-- back edge
	box(ctx, "Flame", "a", T(0, top + h1 / 2 - 0.02, 0), Vector3.new(m1.X, h1 + 0.04, m1.Y), "neon")
	local base = Vector3.new(m1.X, 0.66, m1.Y)
	Kit.wedge(ctx, "Flame", "a", T(0, top + h1 - 0.02 + base.Y / 2, 0), base, "neon")
	local tipF = Vector3.new(m1.X * 0.64, 0.8, 0.52)
	local foot = T(0, top + h1 + base.Y - 0.3, -(m1.Y / 2 - tipF.Z / 2) + 0.02) * R(22, 0, 0)
	Kit.wedge(ctx, "Flame", "a", foot * T(0, tipF.Y / 2, 0), tipF, "neon")
	local y = (foot * Vector3.new(0, tipF.Y, tipF.Z / 2)).Y

	A.body = body
	A.bodySize = size
	A.segs = { { cf = body, size = size } }
	A.head = body
	A.headSize = size
	A.tailBase = body * CFrame.new(0, -HB / 2, D * 0.2)
	A.tailScale = 0.6
	A.tailMode = "none"
	A.tailTip = tipAt
	A.neck = body * CFrame.new(0, HB / 2, 0)
	A.neckR = W * 0.3
	A.hold = body * Vector3.new(0, -HB * 0.2, -D / 2 - 0.25)
	A.wingRoot = body * Vector3.new(W / 2, HB * 0.1, 0)
	A.wingScale = 0.7
	A.size = y + 0.1
	-- big friendly eyes high on the face, a small smile under them, the blush under the eyes' outer
	-- halves with a gap of face colour above it (review round 4: blush low on the face stuck out at
	-- its corners as tabs; dev round 6: on a face 0.9 tall the smile's corners met the eyes and read as
	-- a spectacle bridge, so the face is 1.16 tall; Codex blind eye review 2026-12-10: raised to -0.55
	-- of the eye height, the blush met the eyes' lower outer corners, so it is back at the default)
	A.eyeScale = 1.4
	A.eyeSpread = 0.34
	A.eyeY = 0.3
	ctx.flags.mouth = ctx.flags.mouth or 0.2
	ctx.flags.mouthY = ctx.flags.mouthY or -0.62
	ctx.flags.blushX = ctx.flags.blushX or 0.5
	A.defaults = { ears = "none", tail = "none", snout = "none" }
end

local FORMS: { [string]: (Ctx, Anatomy) -> () } = {
	wisp = wisp,
}

plans.spirit = function(ctx: Ctx, A: Anatomy)
	local form = ctx.p.form
	local build = if type(form) == "string" then FORMS[form] else nil
	if not build then
		error(`PetBuilder: spirit plan has no form "{tostring(form)}" ({ctx.speciesId})`)
	end
	build(ctx, A)
end

return plans
