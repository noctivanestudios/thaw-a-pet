--!strict
-- Body plan `object` (spec rev 148 batch B1, BST-02; docs/notes/BESTIARY-148.md §3): a living object on
-- stubby feet whose body is the head (eyes on its front face, as the blob plan does); `p.form` picks
-- `jar` (Jarling), `crate` (Mimic Crate) or `shrine` (Wandering Bellshrine). Animation family slime
-- (Logic/PetAnim: it hops and squashes as one body), default archetype Vaulter (Config/Archetypes).
-- PetParts/Plans loads every plan this table holds and refuses an id it already has.
--
-- Each form builds the object itself; the species' extra (the lid beads, the tongue, the bell) comes
-- from its fx in PetParts/FxConstruct, placed on what the plan records in ctx.flags (`objLid` /
-- `objLidSize`, `bellHook` / `bellDrop`). Every object has a face on its forward side: two big eyes
-- in fixed frames on the face carrier (A.eyeMode "fixed", so the eyes lie flat on exactly the part
-- the form chose) and, except on the crate (its open lid is the smile), a small smile under them.
-- Everything is mirrored or on the centre line.

local Kit = require(script.Parent.Kit)

type Ctx = Kit.Ctx
type Anatomy = Kit.Anatomy

local T, R = Kit.T, Kit.R
local box, mass, pair, post = Kit.box, Kit.mass, Kit.pair, Kit.post
local hex = Color3.fromHex

local plans: { [string]: Kit.PlanFn } = {}

-- the shrine's pillars and feet (the brief's #BFB59A: a shade under the base stone)
local PILLAR = hex("#BFB59A")

local function setBody(A: Anatomy, cf: CFrame, size: Vector3)
	A.body = cf
	A.bodySize = size
	A.segs = { { cf = cf, size = size } }
end

-- Two eyes of height `d` on the front face of the box (cf, size), `x` either side of its middle and
-- `y` above it (studs, box-local): fixed frames lying flat on that face, looking out of it. A.head /
-- A.headSize must be set first (Features.eyes sizes eyes from them: eyeScale is solved for `d`).
local function faceEyes(A: Anatomy, cf: CFrame, size: Vector3, x: number, y: number, d: number)
	local frames = {}
	for _, s in { -1, 1 } do
		local p = cf * Vector3.new(s * x, y, -size.Z / 2)
		table.insert(frames, Kit.facing(p, cf.LookVector, cf.UpVector))
	end
	A.eyeMode = "fixed"
	A.eyePos = frames
	A.eyeScale = d / (0.32 * math.min(A.headSize.X, A.headSize.Y))
end

-- the anchors every form shares (tail, neck, hold, wing root), from the body box
local function anchors(A: Anatomy, body: CFrame, size: Vector3)
	local p = body.Position
	A.tailBase = CFrame.new(p + Vector3.new(0, 0, size.Z / 2))
	A.tailScale = 0.8
	A.tailMode = "air"
	A.tailTip = A.tailBase.Position
	A.neck = CFrame.new(p + Vector3.new(0, size.Y * 0.4, 0))
	A.neckR = 0.9
	A.hold = p + Vector3.new(0, -size.Y * 0.2, -(size.Z / 2 + 0.25))
	A.wingRoot = p + Vector3.new(size.X / 2, size.Y * 0.1, 0)
	A.wingScale = 0.8
	A.size = 2.2
	A.defaults = { ears = "none", tail = "none", snout = "none" }
end

-- jar (Jarling): a terracotta jar walking on two stubby feet. A narrow foot ring, a wide belly stepped
-- at every edge, a cream glaze band round the belly carrying the eyes, a smile on the clay under it;
-- a stepped shoulder, a narrow neck and lip, a dark lid cap with a knob (the lid beads: fx jar_beads).
local function jar(ctx: Ctx, A: Anatomy)
	local W, H, D = 2.0, 1.3, 1.86
	pair(function(s: number)
		box(ctx, "Foot", "a", T(s * 0.61, 0.15, 0.32), Vector3.new(0.54, 0.3, 0.68))
		table.insert(A.feet, T(s * 0.61, 0, 0.32))
	end)
	box(ctx, "Base", "b", T(0, 0.38, 0), Vector3.new(1.42, 0.3, 1.32))
	local by = 0.5 + H / 2
	local body = T(0, by, 0)
	local size = Vector3.new(W, H, D)
	mass(ctx, "Body", "b", body, size, nil, 0.16)
	-- the glaze band wraps the belly's widest step; the eyes sit on its front
	local band = T(0, 1.26, 0)
	local bandSize = Vector3.new(W + 0.1, 0.56, D + 0.1)
	box(ctx, "Glaze", "s", band, bandSize)
	mass(ctx, "Shoulder", "b", T(0, 1.92, 0), Vector3.new(1.15, 0.36, 1.14))
	-- a narrow neck under a flared lip; the lid cap sits inside the lip's rim (round 1: a lid wider
	-- than the lip stacked the top into a stepped pyramid)
	box(ctx, "Neck", "b", T(0, 2.25, 0), Vector3.new(0.72, 0.46, 0.68))
	box(ctx, "Lip", "b", T(0, 2.52, 0), Vector3.new(1.92, 0.2, 1.68))
	local lid = T(0, 2.69, 0)
	local lidSize = Vector3.new(1.28, 0.2, 1.17)
	box(ctx, "Lid", "a", lid, lidSize)
	box(ctx, "LidKnob", "a", T(0, 2.87, 0), Vector3.new(0.32, 0.22, 0.32))
	ctx.flags.objLid = lid
	ctx.flags.objLidSize = lidSize
	setBody(A, body, size)
	A.head = body
	A.headSize = size
	faceEyes(A, band, bandSize, 0.48, 0.01, 0.44)
	ctx.flags.mouth = ctx.flags.mouth or 0.4
	ctx.flags.mouthY = -0.6
	anchors(A, body, size)
end

-- crate (Mimic Crate): a wooden supply crate on four stubby legs, a dark band round the top of the
-- box, iron caps on its corners; the lid is hinged at the back and open a crack in front like a smile
-- (a pink inside showing in the gap; the tongue and the lid's lining: fx mimic_tongue). Its two big
-- eyes sit on the lid's front panel, above the smile, so the face reads the right way up.
local CRATE_OPEN = 10 -- degrees the lid stands open
local function crate(ctx: Ctx, A: Anatomy)
	local W, H, D = 2.0, 0.96, 1.9
	local y0 = 0.3
	for _, f in { 1, -1 } do
		pair(function(s: number)
			post(ctx, "Leg", "s", s * 0.7, -f * 0.6, 0, y0 + 0.06, 0.4)
			table.insert(A.feet, T(s * 0.7, 0, f * 0.6))
		end)
	end
	local top = y0 + H
	local body = T(0, y0 + H / 2, 0)
	local size = Vector3.new(W, H, D)
	box(ctx, "Body", "b", body, size)
	box(ctx, "Band", "s", T(0, top - 0.17, 0), Vector3.new(W + 0.18, 0.2, D + 0.18))
	-- the pink inside fills the box's top, inset from the walls, and rises into the lid's gap
	box(ctx, "Inside", hex("#E88A9A"), T(0, top - 0.04, 0), Vector3.new(W - 0.3, 0.3, D - 0.3))
	-- the lid: its back bottom edge on the hinge line, set a little into the box's back top edge
	local Wl, Hl, Dl = W + 0.1, 0.8, D + 0.08
	local hinge = CFrame.new(0, top - 0.06, D / 2 + 0.03)
	local lid = hinge * R(CRATE_OPEN, 0, 0) * CFrame.new(0, Hl / 2, -Dl / 2)
	local lidSize = Vector3.new(Wl, Hl, Dl)
	box(ctx, "Lid", "b", lid, lidSize)
	box(ctx, "LidBand", "s", lid * CFrame.new(0, -Hl / 2 + 0.1, 0), Vector3.new(Wl + 0.14, 0.12, Dl + 0.14))
	pair(function(s: number)
		box(ctx, "Hinge", "s", hinge * CFrame.new(s * 0.62, 0.06, 0.04), Vector3.new(0.32, 0.22, 0.14))
	end)
	-- iron caps on the box's bottom corners and the lid's back corners: the front of the lid stays
	-- clear round the eyes (round 1: caps on its front corners read as ears or brows from the front
	-- and at phone size, even under its top line)
	local iron = "a"
	pair(function(s: number)
		box(
			ctx,
			"CornerCap",
			iron,
			lid * CFrame.new(s * (Wl / 2 - 0.1), Hl / 2 - 0.22, Dl / 2 - 0.1),
			Vector3.new(0.34, 0.34, 0.34),
			"shiny"
		)
	end)
	for _, f in { 1, -1 } do
		pair(function(s: number)
			box(
				ctx,
				"CornerCap",
				iron,
				CFrame.new(s * (W / 2 - 0.1), y0 + 0.1, -f * (D / 2 - 0.1)),
				Vector3.new(0.34, 0.34, 0.34),
				"shiny"
			)
		end)
	end
	ctx.flags.objLid = lid
	ctx.flags.objLidSize = lidSize
	ctx.flags.objMouth = T(0, top, 0)
	setBody(A, body, size)
	A.head = lid
	A.headSize = lidSize
	faceEyes(A, lid, lidSize, 0.5, 0.06, 0.5)
	ctx.flags.noMouth = true
	anchors(A, body, size)
end

-- shrine (Wandering Bellshrine): a little walking shrine. A stone plinth on four stubby feet, the
-- stepped base block with the face on its front, a ledge over the face like a brow, two pillars, a
-- stepped gold roof with upturned wedge corners and a finial; the bell hangs from the roof between
-- the pillars (fx shrine_bell, from ctx.flags.bellHook).
local function shrine(ctx: Ctx, A: Anatomy)
	for _, f in { 1, -1 } do
		pair(function(s: number)
			box(ctx, "Foot", PILLAR, T(s * 0.72, 0.14, f * 0.62), Vector3.new(0.46, 0.28, 0.5))
			table.insert(A.feet, T(s * 0.72, 0, f * 0.62))
		end)
	end
	box(ctx, "Base", "b", T(0, 0.37, 0), Vector3.new(2.24, 0.26, 2.04))
	local H = 1.0
	local by = 0.46 + H / 2
	local body = T(0, by, 0)
	local size = Vector3.new(1.96, H, 1.8)
	mass(ctx, "Body", "b", body, size, nil, 0.1)
	local deckY = by + H / 2 + 0.03
	box(ctx, "Deck", "b", T(0, deckY, 0), Vector3.new(2.16, 0.14, 1.98))
	local deckTop = deckY + 0.07
	local pillarH = 1.25
	local roofY = deckTop - 0.02 + pillarH + 0.06
	pair(function(s: number)
		box(ctx, "Pillar", PILLAR, T(s * 0.74, deckTop - 0.02 + pillarH / 2, 0), Vector3.new(0.28, pillarH, 0.28))
		box(ctx, "PillarCap", "s", T(s * 0.74, roofY - 0.13, 0), Vector3.new(0.4, 0.14, 0.4), "shiny")
	end)
	local roofSize = Vector3.new(2.5, 0.16, 2.24)
	box(ctx, "Roof", "s", T(0, roofY, 0), roofSize, "shiny")
	box(ctx, "RoofMid", "s", T(0, roofY + 0.17, 0), Vector3.new(1.86, 0.22, 1.66), "shiny")
	box(ctx, "RoofTop", "s", T(0, roofY + 0.36, 0), Vector3.new(1.18, 0.2, 1.0), "shiny")
	-- upturned eaves: a wedge on each corner of the roof, its tall back at the corner, its slope
	-- running down towards the middle along the diagonal
	for _, f in { 1, -1 } do
		pair(function(s: number)
			local corner = Vector3.new(s * (roofSize.X / 2 - 0.16), roofY + 0.08 + 0.14, -f * (roofSize.Z / 2 - 0.16))
			local inward = Vector3.new(-s, 0, f).Unit
			Kit.wedge(ctx, "Eave", "s", CFrame.lookAt(corner, corner + inward), Vector3.new(0.3, 0.3, 0.5), "shiny")
		end)
	end
	local finialY = roofY + 0.46
	box(ctx, "Finial", "s", T(0, finialY + 0.2, 0), Vector3.new(0.18, 0.44, 0.18), "shiny")
	-- a pointed tip: a gable of two wedges, slopes facing out to the sides (round 1: a cube turned 45
	-- degrees read as a tilted block from the card view)
	local tip = T(0, finialY + 0.55, 0)
	pair(function(s: number)
		Kit.wedge(
			ctx,
			"FinialTip",
			"s",
			tip * CFrame.new(s * 0.08, 0, 0) * R(0, -s * 90, 0),
			Vector3.new(0.3, 0.3, 0.16),
			"shiny"
		)
	end)
	ctx.flags.bellHook = T(0, roofY - roofSize.Y / 2, 0)
	ctx.flags.bellDrop = roofY - roofSize.Y / 2 - deckTop
	setBody(A, body, size)
	A.head = body
	A.headSize = size
	faceEyes(A, body, size, 0.5, 0.14, 0.46)
	ctx.flags.mouth = ctx.flags.mouth or 0.4
	ctx.flags.mouthY = -0.7
	anchors(A, body, size)
end

local FORMS: { [string]: (ctx: Ctx, A: Anatomy) -> () } = { jar = jar, crate = crate, shrine = shrine }

plans.object = function(ctx: Ctx, A: Anatomy)
	local form = ctx.p.form
	local build = FORMS[if type(form) == "string" then form else "jar"]
	assert(build, `PetParts/PlansObject: unknown object form "{tostring(form)}" on {ctx.speciesId}`)
	build(ctx, A)
end

return plans
