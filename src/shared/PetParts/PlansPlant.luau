--!strict
-- Body plan `plant` (spec rev 148 batch D, BST-05; docs/notes/BESTIARY-148.md §3, docs/notes/BESTIARY-148-D.md):
-- three forms, picked by the recipe's `p.form`:
--   seed      Sproutling: a stepped seed body (a narrow foot step, the wide body with the face and a
--             cream belly, a narrower crown step), a short stem with two leaves in a V on top and three
--             root toes a side fanning forwards out of the foot step.
--   mushroom  Capling: a stout stem body with the face on it, under a wide stepped cap (spots on top,
--             on the sides and at the back, never a pair on the front: BST-01 read that as a second
--             face) with a pale gill slab under the brim; two root feet. The hat line keeps the eyes
--             under the gills.
--   bloom     Snapbloom: a root-ball body on two root feet, a stem neck with two leaf arms, a green
--             calyx and a bud head of two magenta petal halves held a little open (the upper one tipped
--             up, the lower one down) round a soft pink inside; the eyes on the upper petal (the Head),
--             three petal tips on its crown so it reads as a flower bud, not a clam or a mouth on a stalk.
-- Everything is Block and Wedge (PETBUILDER "Shapes"), mirrored through Kit.pair or on the centre line.
-- Animation family slime (Logic/PetAnim: the whole pet hops and squashes), default archetype Runner
-- (Config/Archetypes). PetParts/Plans loads every plan this table holds and refuses an id it already has.

local Kit = require(script.Parent.Kit)

type Ctx = Kit.Ctx
type Anatomy = Kit.Anatomy
type Paint = Kit.Paint

local T, R = Kit.T, Kit.R
local box, mass, seg, pair = Kit.box, Kit.mass, Kit.seg, Kit.pair
local hex = Color3.fromHex

local plans: { [string]: Kit.PlanFn } = {}

-- root brown (the seed's toes, the bulb's root ball) and the darker root feet under it
local ROOT = hex("#6B4A2E")
local ROOT_DARK = hex("#563A22")

local function num(v: any, d: number): number
	return if type(v) == "number" then v else d
end

-- the face anchors every form shares: the body (or bud) is the head, no ears, snout or tail
local function anchors(A: Anatomy, body: CFrame, size: Vector3, head: CFrame, headSize: Vector3)
	A.body = body
	A.bodySize = size
	A.segs = { { cf = body, size = size } }
	A.head = head
	A.headSize = headSize
	A.tailBase = body * CFrame.new(0, 0, size.Z / 2)
	A.tailScale = 0.7
	A.tailMode = "none"
	A.tailTip = body * Vector3.new(0, 0, size.Z / 2)
	A.neck = head * CFrame.new(0, -headSize.Y / 2, 0)
	A.neckR = headSize.X * 0.3
	A.wingRoot = body * Vector3.new(size.X / 2, size.Y * 0.2, 0)
	A.wingScale = 0.7
	A.defaults = { ears = "none", tail = "none", snout = "none" }
end

-- A flat leaf from `root` along `along`, `len` long, `w` wide and `t` thick, its blade in the plane of
-- `along` and `across`: a plate over the inner 0.6 of its length and a wedge tip over the rest, the
-- `+across` edge running straight to the point and the other edge sloping in to it. Two parts; built
-- inside Kit.pair, the right leaf is the exact mirror of the left (the frame's X is along x across).
local function leaf(
	ctx: Ctx,
	name: string,
	paint: Paint,
	root: Vector3,
	along: Vector3,
	across: Vector3,
	len: number,
	w: number,
	t: number
)
	local y = along.Unit
	local z = (across - y * across:Dot(y)).Unit
	local x = y:Cross(z)
	box(ctx, name, paint, CFrame.fromMatrix(root + y * (0.3 * len), x, y, z), Vector3.new(t, 0.6 * len, w))
	Kit.wedge(
		ctx,
		name .. "Tip",
		paint,
		CFrame.fromMatrix(root + y * (0.8 * len), x, y, z),
		Vector3.new(t, 0.4 * len, w)
	)
end

-- A pointed tip on the centre line: two wedges meeting in a gable (slopes facing out to both sides),
-- `w` wide, `h` tall and `d` deep, standing on `foot` (Y up). Reads pointed from the front.
local function gable(
	ctx: Ctx,
	name: string,
	paint: Paint,
	foot: CFrame,
	w: number,
	h: number,
	d: number,
	finish: Kit.Finish
)
	local at = foot * CFrame.new(0, h / 2, 0)
	pair(function(s: number)
		Kit.wedge(
			ctx,
			name,
			paint,
			at * CFrame.new(s * w / 4, 0, 0) * R(0, -s * 90, 0),
			Vector3.new(d, h, w / 2),
			finish
		)
	end)
end

-- seed: the Sproutling ---------------------------------------------------------------------------------
local function seedForm(ctx: Ctx, A: Anatomy)
	local p = ctx.p
	local bw, bh = num(p.bw, 1), num(p.bh, 1)
	local W, H, D = 1.72 * bw, 1.5 * bh, 1.5
	-- the root toes lift the seed this far off the ground
	local lift = 0.3
	-- foot step: narrower than the body, the toes grow out of it
	local footH = 0.36
	box(ctx, "SeedFoot", "b", T(0, lift + footH / 2, 0), Vector3.new(W * 0.7, footH, D * 0.72))
	local by = lift + footH - 0.06 + H / 2
	local body = T(0, by, 0)
	local size = Vector3.new(W, H, D)
	mass(ctx, "Body", "b", body, size)
	-- the cream belly on the lower front, its top under the eyes (the smile sits on it)
	Kit.overlay(
		ctx,
		"Belly",
		"s",
		{ cf = body, size = size },
		T(0, by - H * 0.27, D * 0.12),
		Vector3.new(W * 0.6, H * 0.34, D * 0.8)
	)
	-- crown step: the seed narrows towards its top
	local crownSize = Vector3.new(W * 0.7, 0.42, D * 0.7)
	local crownY = by + H / 2 + crownSize.Y / 2 - 0.08
	mass(ctx, "SeedCrown", "b", T(0, crownY, 0), crownSize)
	-- a short stem and two leaves in a V, their blades turned up and a little forwards so they read
	-- from the front and from the card camera above
	local top = crownY + crownSize.Y / 2
	local stemTop = top + 0.34
	seg(ctx, "Stem", "a", Vector3.new(0, top - 0.12, 0), Vector3.new(0, stemTop, 0), 0.2)
	pair(function(s: number)
		local rise = math.rad(34)
		leaf(
			ctx,
			"Leaf",
			"a",
			Vector3.new(s * 0.06, stemTop - 0.04, 0),
			Vector3.new(s * math.cos(rise), math.sin(rise), -0.12),
			Vector3.new(0, 0.55, -0.85),
			1.1,
			0.56,
			0.12
		)
	end)
	-- three short, stubby root toes a side, close together and pointing forwards out of the foot
	-- step, so each side reads as a little root foot (dev round: long toes splayed all round read as
	-- a spider's legs)
	pair(function(s: number)
		local hip = Vector3.new(s * W * 0.22, lift + 0.12, -0.12)
		for _, toe in
			{ Vector3.new(s * 0.26, 0.09, -0.6), Vector3.new(s * 0.5, 0.09, -0.52), Vector3.new(s * 0.66, 0.09, -0.3) }
		do
			seg(ctx, "Root", ROOT, hip, toe, 0.2)
		end
	end)
	anchors(A, body, size, body, size)
	A.hold = body * Vector3.new(0, -H * 0.2, -D / 2 - 0.25)
	A.size = H + 1
	A.eyeScale = 1.25
	A.eyeSpread = 0.44
	A.eyeY = 0.2
	ctx.flags.mouth = ctx.flags.mouth or 0.38
end

-- mushroom: the Capling --------------------------------------------------------------------------------
local function mushroomForm(ctx: Ctx, A: Anatomy)
	local p = ctx.p
	local bw, bh = num(p.bw, 1), num(p.bh, 1)
	local W, H, D = 1.45 * bw, 1.4 * bh, 1.35 * bw
	local lift = 0.26
	-- two root feet peeking out in front, under a wider foot slab (a stout bolete's stem)
	pair(function(s: number)
		box(ctx, "Foot", ROOT, T(s * W * 0.27, 0.16, 0.5), Vector3.new(0.52, 0.32, 0.82))
	end)
	box(ctx, "StemFoot", "b", T(0, lift + 0.17, 0), Vector3.new(W * 1.1, 0.34, D * 1.1))
	local by = lift + 0.28 + H / 2
	local body = T(0, by, 0)
	local size = Vector3.new(W, H, D)
	mass(ctx, "Body", "b", body, size)
	-- the cap: a domed brim (deep steps, so it rounds over above and under) sunk into the stem's top
	-- and a smaller dome on it (dev round: two flat slabs read as a tiered cake)
	local CAP_BEVEL, TOP_BEVEL = 0.3, 0.32
	local capSize = Vector3.new(W * 1.76, 0.84, D * 1.74)
	local capY = by + H / 2 + capSize.Y / 2 - 0.16
	local cap = T(0, capY, 0)
	mass(ctx, "Cap", "s", cap, capSize, nil, CAP_BEVEL)
	local topSize = Vector3.new(capSize.X * 0.56, 0.5, capSize.Z * 0.56)
	local capTop = T(0, capY + capSize.Y / 2 + topSize.Y / 2 - 0.12, 0)
	mass(ctx, "CapTop", "s", capTop, topSize, nil, TOP_BEVEL)
	-- pale gills under the brim, inside its lower step, hanging just below the cap
	local capBottom = capY - capSize.Y / 2
	local underW = capSize.X - 2 * Kit.stepOf(capSize, CAP_BEVEL)
	local underD = capSize.Z - 2 * Kit.stepOf(capSize, CAP_BEVEL)
	box(ctx, "Gills", hex("#F3D6CB"), T(0, capBottom - 0.02, 0), Vector3.new(underW * 0.94, 0.12, underD * 0.92))
	-- cream spots: on top of the dome and on the brim's top either side of it (never a pair on the
	-- front, BST-01: it read as a second face; none on the brim's flanks, judge round 3: they stuck out
	-- past the brim's edge as tabs)
	Kit.patch(ctx, "CapSpot", "a", capTop, topSize, Vector3.new(0, 1, 0), 0.5, nil, nil, TOP_BEVEL)
	pair(function(s: number)
		local at = Vector3.new(s * capSize.X * 0.37, capSize.Y / 2, capSize.Z * 0.12)
		Kit.patch(ctx, "CapSpot", "a", cap, capSize, at, 0.32, nil, nil, CAP_BEVEL)
	end)
	anchors(A, body, size, body, size)
	-- the eyes stay under the gills (head-local height of the gill slab's foot, less a margin)
	local gillFoot = capBottom - 0.08 - by
	ctx.flags.hatLine = (gillFoot - 0.06 + 0.03) / H
	A.hold = body * Vector3.new(0, -H * 0.2, -D / 2 - 0.25)
	A.size = H + 1.2
	A.eyeScale = 1.2
	A.eyeSpread = 0.42
	A.eyeY = 0.24
	ctx.flags.mouth = ctx.flags.mouth or 0.34
end

-- bloom: the Snapbloom ---------------------------------------------------------------------------------
local function bloomForm(ctx: Ctx, A: Anatomy)
	local p = ctx.p
	local hs = num(p.hs, 1)
	-- the root ball (the Body) on two root feet, a narrower bulb shoulder on it
	local W, H, D = 1.75, 1.05, 1.6
	local lift = 0.26
	pair(function(s: number)
		box(ctx, "Foot", ROOT_DARK, T(s * 0.46, 0.16, 0.45), Vector3.new(0.56, 0.32, 0.9))
	end)
	local by = lift + H / 2
	local body = T(0, by, 0)
	local size = Vector3.new(W, H, D)
	mass(ctx, "Body", ROOT, body, size)
	local bulbSize = Vector3.new(W * 0.7, 0.36, D * 0.7)
	local bulbY = by + H / 2 + bulbSize.Y / 2 - 0.08
	mass(ctx, "Bulb", ROOT, T(0, bulbY, 0), bulbSize)
	-- the stem neck and its two leaf arms, held out and a little forwards like arms
	local stem0 = bulbY + bulbSize.Y / 2 - 0.1
	local stemH = 1.05
	local stem1 = stem0 + stemH
	seg(ctx, "Stem", "s", Vector3.new(0, stem0, 0), Vector3.new(0, stem1, 0), 0.4)
	pair(function(s: number)
		local rise = math.rad(22)
		leaf(
			ctx,
			"Leaf",
			"s",
			Vector3.new(s * 0.14, stem0 + stemH * 0.42, -0.04),
			Vector3.new(s * math.cos(rise), math.sin(rise), -0.3),
			Vector3.new(0, 0.6, -0.8),
			1.4,
			0.66,
			0.13
		)
	end)
	-- the calyx cupping the bud, and a green sepal hugging each side of the lower petal (pointed up,
	-- its flat back against the petal), so the bud sits in a green cup. The back sinks only 0.02 into
	-- the petal, so the slope stays clear of the tipped petal's raised end (0.08 before the Codex pet
	-- review 2026-12-10: the petal cut a pink notch through the slope)
	local calyxSize = Vector3.new(1.2, 0.3, 1.1)
	local calyxY = stem1 + calyxSize.Y / 2 - 0.08
	box(ctx, "Calyx", "s", T(0, calyxY, 0), calyxSize)
	local lowSize = Vector3.new(1.82, 0.6, 1.66) * hs
	pair(function(s: number)
		local w, h = 0.32, 0.66
		Kit.wedge(
			ctx,
			"Sepal",
			"s",
			T(s * (lowSize.X / 2 + w / 2 - 0.02), calyxY + calyxSize.Y / 2 - 0.06 + h / 2, 0) * R(0, -s * 90, 0),
			Vector3.new(0.84, h, w)
		)
	end)
	-- the bud: a lower petal tipped down at the front and an upper petal (the Head) tipped up, a
	-- little open between them round the pink inside
	local lowY = calyxY + calyxSize.Y / 2 + lowSize.Y / 2 - 0.08
	mass(ctx, "Petal", "b", T(0, lowY, 0) * R(-7, 0, 0), lowSize)
	local gap = 0.2 * hs
	local headSize = Vector3.new(2.08, 1.22, 1.86) * hs
	local headY = lowY + lowSize.Y / 2 + gap + headSize.Y / 2
	local head = T(0, headY, 0.02) * R(6, 0, 0)
	mass(ctx, "Head", "b", head, headSize)
	-- the inside, set back from both petals' fronts so the opening shows soft pink
	local insideH = (headY - headSize.Y / 2) - (lowY + lowSize.Y / 2) + 0.36 * hs
	box(
		ctx,
		"PetalInside",
		"a",
		T(0, (headY - headSize.Y / 2 + lowY + lowSize.Y / 2) / 2, -0.1 * hs),
		Vector3.new(1.5 * hs, insideH, 1.36 * hs)
	)
	-- three petal tips on the crown, a tulip's: a gable on the centre line at the front and one point
	-- at each outer corner
	local crown = head * CFrame.new(0, headSize.Y / 2 - 0.08, 0)
	gable(ctx, "PetalTip", "b", crown * CFrame.new(0, 0, -0.24 * hs), 0.66 * hs, 0.52 * hs, 0.5 * hs)
	pair(function(s: number)
		Kit.wedge(
			ctx,
			"PetalTip",
			"b",
			crown * CFrame.new(s * 0.62 * hs, 0.17 * hs, 0.06 * hs) * R(0, s * 90, 0),
			Vector3.new(0.5 * hs, 0.42 * hs, 0.36 * hs)
		)
	end)
	anchors(A, body, size, head, headSize)
	A.hold = T(0, lowY, lowSize.Z / 2 + 0.3).Position
	A.size = headY + headSize.Y / 2
	A.eyeScale = 1.15
	A.eyeSpread = 0.42
	A.eyeY = -0.02
	-- no default smile: the open bud is its mouth
	ctx.flags.noMouth = true
end

local FORMS: { [string]: (Ctx, Anatomy) -> () } = {
	seed = seedForm,
	mushroom = mushroomForm,
	bloom = bloomForm,
}

plans.plant = function(ctx: Ctx, A: Anatomy)
	local form = ctx.p.form
	local build = if type(form) == "string" then FORMS[form] else nil
	if not build then
		error(`PetBuilder: plant plan has no form "{tostring(form)}" ({ctx.speciesId})`)
	end
	build(ctx, A)
end

return plans
