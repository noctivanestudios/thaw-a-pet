--!strict
-- Fx of rev 148 batch C (BST-03, the turned woodland: Giltbun, Glintfox, Prismquill, Gildhorn Stag,
-- Lumenbark Bear; docs/notes/BESTIARY-148.md §3, the Hallow look). Each species echoes a Birch
-- original (Mossbun, Fernfox, Barkquill, Silverbirch Stag, Elderbark Bear) turned by the light: a
-- cream and gold coat and Hallow crystals that change the silhouette (ear tips, a tail brush,
-- quills, antlers, a sapling), plus thin gold veins. Crystals, veins and gems come from
-- PetParts/Hallow. One handler per fx id, as in PetParts/Fx (stages pre, shape, post); PetParts/Fx
-- loads this table and refuses an id it already has.

local Kit = require(script.Parent.Kit)
local Hallow = require(script.Parent.Hallow)

type Ctx = Kit.Ctx
type Anatomy = Kit.Anatomy

local V = Kit.V
local HC = Hallow.C

local handlers: { [string]: Kit.FxHandler } = {}

-- head and body scales for sizing extras (as PetParts/Fx)
local function hk(A: Anatomy): number
	return math.min(A.headSize.X, A.headSize.Y) / 1.2
end

local function bk(A: Anatomy): number
	return math.clamp((A.bodySize.X + A.bodySize.Z) / 4.1, 0.45, 1.6)
end

-- the parts built so far whose base name (trailing digits dropped) is `base`, left of the centre
-- line, front to back; their right twins are their mirror images (Kit.pair built them)
local function leftOf(ctx: Ctx, base: string): { BasePart }
	local out = {}
	for _, rec in ctx.recs do
		local part = rec.part
		if string.gsub(part.Name, "%d+$", "") == base and part.CFrame.Position.X < -1e-3 then
			table.insert(out, part)
		end
	end
	table.sort(out, function(a: BasePart, b: BasePart): boolean
		return a.CFrame.Position.Z < b.CFrame.Position.Z
	end)
	return out
end

-- the left part's frame on side `s` (its mirror image on the right)
local function sideFrame(part: BasePart, s: number): CFrame
	return if s < 0 then part.CFrame else Kit.mirror(part.CFrame)
end

-- Giltbun (Mossbun turned): each long ear's tip forks into a V of two crystal blades tapering from
-- the ear's width, the tall one leaning out and glowing, the short one leaning in; and one small
-- crystal on the crown where the Mossbun's moss tuft grows (blind reviews 2026-12-08: a prism
-- with a narrower tip, gold below and cream above, read as a sharpened pencil) -------------------
handlers.crystal_ear_tips = {
	post = function(ctx: Ctx, A: Anatomy)
		local e = hk(A)
		for _, ear in leftOf(ctx, "Ear") do
			Kit.pair(function(s: number)
				local cf = sideFrame(ear, s)
				local up = cf.UpVector
				-- the ear's own across axis, pointing away from the head: the blades lean in the
				-- ear's plane, so their flat faces stay parallel to (and inside) the ear's
				local out = if cf.RightVector.X * s < 0 then -cf.RightVector else cf.RightVector
				-- blades a step thinner than the ear, rooted in its tip, so the tip turns to crystal
				local depth = ear.Size.Z - 0.1
				local w = ear.Size.X
				local top = ear.Size.Y / 2
				Hallow.blade(
					ctx,
					"EarCrystal",
					Hallow.frame(cf * Vector3.new(0, top - 0.16 * e, 0) + out * (w * 0.1), (up + out * 0.3).Unit, out),
					0.82 * e,
					w * 0.78,
					{ glow = true, depth = depth, sink = 0.1 * e }
				)
				Hallow.blade(
					ctx,
					"EarShard",
					Hallow.frame(cf * Vector3.new(0, top - 0.12 * e, 0) - out * (w * 0.2), (up - out * 0.55).Unit, out),
					0.52 * e,
					w * 0.5,
					{ depth = depth - 0.05, sink = 0.1 * e }
				)
			end)
		end
		-- the crown: one small squat crystal on the centre line where the Mossbun's moss grows (blind
		-- review round 4: three crystals between the ears read as a tiara)
		local p, n = Hallow.onFace(A.head, A.headSize, Vector3.new(0, 1, 0.05))
		Hallow.blade(ctx, "CrownCrystal", Hallow.frame(p, n, Vector3.xAxis), 0.34 * e, 0.36 * e, {
			glow = true,
			depth = 0.24 * e,
			sink = 0.1 * e,
		})
	end,
}

-- Giltbun: a crystal standing up out of the fluffy tail, its point seen from the side and over the
-- hip from the card view (render check 2026-12-08: a small one leaning back hid behind the body)
handlers.crystal_tail_tip = {
	post = function(ctx: Ctx, A: Anatomy)
		-- the sitter's fluffy tail is a stepped mass of this size centred on the tail tip (Features.tail)
		local t = A.tailScale
		local host = CFrame.new(A.tailTip)
		local size = Vector3.new(0.82, 0.78, 0.78) * t
		Hallow.grow(ctx, "TailCrystal", host, size, Vector3.new(0, 1, 0.25), 0.95 * t, 0.42 * t, {
			lean = V(0, 0.2, -0.45),
			tip = "chisel",
			face = V(0, 1, 0.5),
			glow = true,
			sink = 0.14 * t,
		})
	end,
}

-- Giltbun: one slanting gold inlay runs up each inner ear toward its crystal.
handlers.gold_veins_ears = {
	post = function(ctx: Ctx, A: Anatomy)
		local e = hk(A)
		for _, inner in leftOf(ctx, "EarInner") do
			Kit.pair(function(s: number)
				local cf = sideFrame(inner, s)
				-- the inner ear's across axis in shares, pointing away from the head
				local o = if cf.RightVector.X * s < 0 then -1 else 1
				Hallow.vein(ctx, "EarVein", cf, inner.Size, {
					Vector3.new(-o * 0.15, -0.85, -1),
					Vector3.new(o * 0.4, 0.78, -1),
				}, math.min(0.06 * e, inner.Size.X * 0.4), { bevel = 0, lift = 0.02 })
			end)
		end
	end,
}

-- Glintfox (Fernfox turned): its own tail, a short russet fur root held out behind and a crystal
-- fan breaking out of it, about twice the fur's width: three blades in the tail's upright plane
-- (seen from the side), splayed about 25 degrees apart: a long gold one along the tail, a deeper
-- gold one under it and a short glowing one over it. The tail is held low, so from the front the
-- head hides it (blind reviews 2026-12-08: a steep crystal brush rose between the ears as a horn;
-- crossed blades kept the Fernfox's outline, overlap 0.91) --------------------------------------
handlers.crystal_tail = {
	post = function(ctx: Ctx, A: Anatomy)
		-- Lift the brush clear of the fur in the card view, below the ear tips from the front.
		local B = A.tailBase * CFrame.Angles(math.rad(-1), 0, 0)
		local t = A.tailScale
		local function P(x: number, y: number, f: number): Vector3
			return B * V(x * t, y * t, f * t)
		end
		Kit.seg(ctx, "Tail", "b", B.Position, P(0, 0.3, -0.62), 0.5 * t)
		-- Keep the blade roots just narrower than the fur bar to avoid pale slivers.
		Kit.seg(ctx, "Tail", "b", P(0, 0.24, -0.5), P(0, 0.52, -0.87), 0.78 * t)
		-- The three blades fan out in the upright plane, rooted inside the fur.
		local root = P(0, 0.48, -0.82)
		type Blade = { name: string, dir: Vector3, len: number, w: number, depth: number, paint: Color3, glow: boolean }
		local fan: { Blade } = {
			{
				name = "TailGlow",
				dir = V(0, 1.46, -1),
				len = 1.45,
				w = 0.72,
				depth = 0.24,
				paint = HC.glow,
				glow = true,
			},
			{
				name = "TailCrystal",
				dir = V(0, 0.42, -1),
				len = 2.15,
				w = 0.76,
				depth = 0.4,
				paint = HC.crystal,
				glow = false,
			},
			{
				name = "TailShard",
				dir = V(0, -0.08, -1),
				len = 1.71,
				w = 0.66,
				depth = 0.36,
				paint = HC.vein,
				glow = false,
			},
		}
		local tip = root
		for _, b in fan do
			local dir = B:VectorToWorldSpace(b.dir).Unit
			Hallow.blade(ctx, b.name, Hallow.frame(root, dir, Vector3.yAxis), b.len * t, b.w * t, {
				glow = b.glow,
				paint = b.paint,
				depth = b.depth * t,
				sink = 0.12 * t,
			})
			if b.name == "TailCrystal" then
				tip = root + dir * b.len * t
			end
		end
		A.tailTip = tip
	end,
}

-- Glintfox: a crystal ruff, the fox's cheek fluff turned to crystal: on each side of the head a fan of
-- three thorns sweeping out and back, a short pale one low, a long gold one in the middle and a
-- glowing one at the eye line, so from the front the face is framed by crystal (blind review round
-- 3: the tail alone kept the Fernfox's outline; render check round 4: one thorn a cheek read poorer
-- than the Common Giltbun)
handlers.crystal_ruff = {
	post = function(ctx: Ctx, A: Anatomy)
		local e = hk(A)
		-- per thorn: the point on the head's side (shares), its sweep (head space, added to the
		-- normal), length, root width, depth and paint; the middle one glows
		type Thorn = { q: Vector3, sweep: Vector3, len: number, w: number, depth: number, paint: Color3, glow: boolean }
		-- (blind review round 4: long thin thorns read as whiskers or sticks side-on; shorter, wider
		-- at the root and swept further back they read as a ruff; gold, not cream)
		local thorns: { Thorn } = {
			{
				q = Vector3.new(1, -0.55, 0.15),
				sweep = Vector3.new(0, -0.5, 0.95),
				len = 0.42,
				w = 0.36,
				depth = 0.2,
				paint = HC.vein,
				glow = false,
			},
			{
				q = Vector3.new(1, -0.2, 0.3),
				sweep = Vector3.new(0, -0.05, 1.05),
				len = 0.62,
				w = 0.48,
				depth = 0.24,
				paint = HC.crystal,
				glow = false,
			},
			{
				q = Vector3.new(1, 0.15, 0.45),
				sweep = Vector3.new(0, 0.3, 1.15),
				len = 0.44,
				w = 0.36,
				depth = 0.2,
				paint = HC.glow,
				glow = true,
			},
		}
		Kit.pair(function(s: number)
			for i, th in thorns do
				local q = Vector3.new(s * th.q.X, th.q.Y, th.q.Z)
				local p, n = Hallow.onFace(A.head, A.headSize, q, nil, 0.1 * e)
				local dir = (n + A.head:VectorToWorldSpace(th.sweep)).Unit
				Hallow.shard(
					ctx,
					if i == 2 then "Ruff" else "RuffShard",
					Hallow.frame(p, dir, Vector3.yAxis),
					th.len * e,
					th.w * e,
					{
						glow = th.glow,
						paint = th.paint,
						depth = th.depth * e,
						sink = 0.1 * e,
					}
				)
			end
		end)
	end,
}

-- Glintfox: a gold sock round each paw, where the light crept up from the ground, as a fox's dark
-- stockings (render check 2026-12-08: diagonal veins up the legs read as scratches; blind review
-- round 4: thin cuffs left it poorer than the Common Giltbun)
handlers.gold_veins_legs = {
	post = function(ctx: Ctx, _A: Anatomy)
		for _, leg in leftOf(ctx, "Leg") do
			Kit.pair(function(s: number)
				local cf = sideFrame(leg, s)
				local h = 0.3
				Kit.box(
					ctx,
					"LegCuff",
					HC.vein,
					cf * CFrame.new(0, -leg.Size.Y / 2 + 0.07 + h / 2, 0),
					Vector3.new(leg.Size.X + 0.09, h, leg.Size.Z + 0.09),
					"shiny"
				)
			end)
		end
	end,
}

-- Prismquill (Barkquill turned): a small pale face (recipe `paleHead`, the cream snout) in front of a
-- big dark umber dome of coat over the whole back and down the flanks to the legs, as tall as and
-- much wider than the head, on a dark brown body, as a hedgehog is mostly spines; on it pale-gold
-- crystal spines sweeping back: a crest right behind the head, three blades facing forwards (a tall
-- one on the spine, a shorter one each side leaning out a little), so from the front spines rise
-- behind the face; three gold teeth standing up along the spine (their triangles seen from the
-- side); three thorns a side over the flanks, leaning only a little out, the middle ones glowing
-- (their triangles face the oblique card view) (blind reviews
-- 2026-12-08: fifteen thin thorns read as a straw fringe from above, terraces as stacked boxes, a
-- coat barely darker than the face lost the hedgehog; render checks: spines straight out to the
-- sides read as wings, a lone spine seen edge-on from the front as a block or candle on the head;
-- round 4: a coat cap over a mid-brown body read as a sheep, flank blades facing the front as ears
-- beside the head and as planks side-on, cream teeth as a stripe from above)
handlers.crystal_quills = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = bk(A)
		local B = A.bodySize
		local up, back = A.body.UpVector, -A.body.LookVector
		-- the dome: from inside the back of the head to past the rump, from the body's middle to the
		-- head's top; a deep step rounds it from the side and from the front
		local headTop = A.head.Position.Y + A.headSize.Y / 2
		local front = A.head.Position.Z + A.headSize.Z / 2 - 0.25 * k
		local rear = A.body.Position.Z + B.Z * 0.6
		-- the coat reaches from inside the back of the head down the flanks to the legs (blind
		-- review round 4: a cap over the upper half left a mid-brown body that read as a sheep or a
		-- dog with spikes)
		local bottom, top = A.body.Position.Y - B.Y * 0.5 + 0.06 * k, headTop
		local coat = CFrame.new(0, (bottom + top) / 2, (front + rear) / 2) * A.body.Rotation
		local size = Vector3.new(B.X * 1.3, top - bottom, rear - front)
		Kit.mass(ctx, "QuillCoat", ctx.pal.a:Lerp(ctx.pal.b, 0.18), coat, size, nil, 0.3)
		-- the front crest: its triangles face forwards (frame X across the pet), the side ones
		-- leaning out only a little, so from the front they rise behind the head, not beside it
		local crest = Hallow.onFace(coat, size, Vector3.new(0, 1, -0.62), 0.3, 0.1 * k)
		Hallow.blade(
			ctx,
			"QuillCrest",
			Hallow.frame(crest, (up * 1.62 + back).Unit, Vector3.xAxis),
			1.64 * k,
			0.84 * k,
			{
				paint = HC.crystal,
				depth = 0.29 * k,
				sink = 0.16 * k,
			}
		)
		-- A pale facet leans forward from the gold to make the central crystal
		-- legible in three-quarter view. Leave this inset at its original size
		-- as the outer crest flares at five stars to keep the facets apart.
		Hallow.blade(
			ctx,
			"QuillFacet",
			Hallow.frame(crest, (up * 2.24 + back).Unit, Vector3.xAxis),
			1.43 * k,
			0.44 * k,
			{ paint = HC.pale, depth = 0.24 * k, sink = 0.14 * k }
		)
		Kit.pair(function(s: number)
			local side = Vector3.new(s, 0, 0)
			-- rooted well inside the dome's top edge: rooted at the edge, the outer slope lay in the
			-- plane of the dome's side (z-fight, round 5 metrics)
			local q = Hallow.onFace(coat, size, Vector3.new(s * 0.38, 1, -0.5), 0.3, 0.1 * k)
			Hallow.blade(
				ctx,
				"QuillCrest",
				Hallow.frame(q, (up * 1.34 + side * 1.12 + back * 0.54).Unit, side),
				1.24 * k,
				0.72 * k,
				{
					paint = HC.vein,
					depth = 0.29 * k,
					sink = 0.14 * k,
				}
			)
		end)
		-- Three gold teeth sweep back along the spine, shrinking toward the tail.
		type Tooth = { z: number, len: number, w: number, paint: Color3 }
		local teeth: { Tooth } = {
			{ z = -0.08, len = 1.32, w = 0.60, paint = HC.vein },
			{ z = 0.36, len = 0.93, w = 0.46, paint = HC.crystal },
			{ z = 0.76, len = 0.61, w = 0.36, paint = HC.vein },
		}
		for _, t in teeth do
			local p = Hallow.onFace(coat, size, Vector3.new(0, 1, t.z), 0.3, 0.1 * k)
			Hallow.shard(ctx, "Quill", Hallow.frame(p, (up + back * 0.85).Unit, -back), t.len * k, t.w * k, {
				paint = t.paint,
				depth = 0.51 * k,
				sink = 0.16 * k,
			})
		end
		-- Stagger the flank quills and turn their faces toward the card camera so the
		-- tips separate from the crest without projecting sideways like wings.
		type Thorn = { q: Vector3, len: number, w: number, paint: Color3 }
		local thorns: { Thorn } = {
			{ q = Vector3.new(1, 0.57, -0.66), len = 0.85, w = 0.5, paint = HC.crystal },
			{ q = Vector3.new(1, -0.14, -0.24), len = 0.66, w = 0.46, paint = HC.glow },
			{ q = Vector3.new(1, 0.47, 0.42), len = 0.78, w = 0.46, paint = HC.vein },
		}
		Kit.pair(function(s: number)
			local side = Vector3.new(s, 0, 0)
			local dir = (side * 0.18 + up * 0.98 + back * 0.81).Unit
			for _, th in thorns do
				local q = Hallow.onFace(coat, size, Vector3.new(s * th.q.X, th.q.Y, th.q.Z), 0.3, 0.12 * k)
				-- Stagger the facet angles so adjacent faces stay distinct at five-star flare.
				local facet = Hallow.frame(q, dir, -back - side * (0.8 + 0.12 * th.q.Z))
				Hallow.shard(ctx, "QuillFan", facet, th.len * k, th.w * k, {
					glow = th.paint == HC.glow,
					paint = th.paint,
					depth = 0.2 * k,
					sink = 0.14 * k,
				})
			end
		end)
	end,
}

-- Gildhorn Stag (Silverbirch Stag turned): antlers of crystal, a beam a side spreading wider than
-- the head with two branches, every point glowing; longer and thicker than the Silverbirch's bone
-- antlers (render checks 2026-12-08: small ones read as pale twigs, steep ones as a tight bunch).
-- Its eyes a little larger than the plan's, as the Silverbirch's read at phone size -------------
handlers.crystal_antlers = {
	shape = function(_ctx: Ctx, A: Anatomy)
		A.eyeScale *= 1.15
	end,
	post = function(ctx: Ctx, A: Anatomy)
		local k = hk(A) * 1.05
		Kit.pair(function(s: number)
			local out = Vector3.new(s, 0, 0)
			local base = Kit.surf(A.head, A.headSize, V(s * 0.35, 1, -0.15)) - Vector3.new(0, 0.06 * k, 0)
			local beam = V(s * 0.72, 1, -0.1).Unit
			local len = 2.15 * k
			-- the beam a long pale-gold blade tapering from its root, seen from the front; the two
			-- tines glowing thorns rooted in it, the low one out to the side (its triangle seen
			-- from the front), the high one forwards (seen from the side)
			Hallow.blade(ctx, "Antler", Hallow.frame(base, beam, out), len, 0.36 * k, {
				depth = 0.24 * k,
				sink = 0.12 * k,
				-- the outer half a step thicker (round 4 metrics: the halves' faces lay level; a
				-- thinner outer half brought its faces level with the low tine's)
				stagger = -0.02,
			})
			-- both tines root on the beam's axis without a sunk end, their roots narrower than the beam
			-- there (Codex pet review 2026-12-10: the low tine's buried end stuck out of the beam's
			-- inner face, the high tine's root corner out of its back)
			local low = base + beam * (0.3 * len)
			Hallow.shard(
				ctx,
				"AntlerTine",
				Hallow.frame(low, V(s * 1.0, 0.45, 0.1).Unit, Vector3.yAxis),
				0.95 * k,
				0.26 * k,
				{
					glow = true,
					paint = HC.glow,
					depth = 0.18 * k,
					sink = 0,
				}
			)
			local high = base + beam * (0.46 * len)
			Hallow.shard(
				ctx,
				"AntlerTine",
				Hallow.frame(high, V(s * 0.2, 0.85, 0.55).Unit, Vector3.yAxis),
				0.75 * k,
				0.21 * k,
				{
					glow = true,
					paint = HC.glow,
					depth = 0.16 * k,
					sink = 0,
				}
			)
		end)
	end,
}

-- Gildhorn Stag: a crystal grown at its chest, lying flush: a glowing pale-gold diamond set in a
-- warm cream diamond (blind reviews 2026-12-08: a clasp with a crystal hanging point down read as an
-- arrow symbol, a cube standing off the chest as a tag)
handlers.crystal_pendant = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = bk(A)
		local B = A.bodySize
		local origin = A.body * Vector3.new(0, B.Y * 0.06, -B.Z * 0.3)
		local p, n = Kit.exit(Kit.shells(ctx, { "Body", "Belly", "Neck" }), origin, A.body.LookVector)
		if not (p and n) then
			p, n = A.body * Vector3.new(0, B.Y * 0.06, -B.Z / 2), Vector3.new(0, 0, -1)
		end
		Hallow.gem(ctx, "Pendant", Hallow.frame(p :: Vector3, n :: Vector3, Vector3.yAxis), 0.62 * k, {
			paint = HC.pale:Lerp(HC.deep, 0.25),
			glowPaint = HC.crystal,
		})
	end,
}

-- Gildhorn Stag: fawn spots of gold leaf, three a side in a loose line along the top of each flank
-- (where the Silverbirch has bark marks; blind reviews 2026-12-08: one or a few scattered squares a
-- flank read as stickers)
handlers.gold_leaf_spots = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = bk(A)
		local B = A.bodySize
		local spots = { Vector3.new(-1, 0.55, -0.3), Vector3.new(-1, 0.68, 0.08), Vector3.new(-1, 0.5, 0.45) }
		local sizes = { 0.26, 0.32, 0.22 }
		for i, q in spots do
			Kit.flankInlay(ctx, "GoldLeaf", HC.crystal, A, q * B / 2, sizes[i] * k)
		end
	end,
}

-- Lumenbark Bear (Elderbark Bear turned): a crystal sapling rooted in its back, as the Elderbark's
-- birch: a narrow gold trunk, a little thinner at the top, rising from the upper back between two
-- short roots, close behind the head and on past its top, so a short trunk shows between the ears;
-- a leader and two branches forking up and out, each ending in a leaf crystal (a cube turned 45
-- degrees, a diamond from the front) in two saturated golds with a small glowing tip on top. The
-- body turned too: big gold-clawed forepaws on the tummy and a glowing chest gem (blind reviews
-- 2026-12-08: an all-neon crown washed into a white cloud; a trunk bent back and forwards behind the
-- head read as a bracket or a handle from the side; round 4: a hidden trunk left the crown floating
-- over the head like a crown or a sun badge, a full-height trunk on a bark mound read as a plank or
-- a backpack, a tall thin body with small paws as not the grandest of five) ----------------------
handlers.lumen_sapling = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = bk(A)
		local B = A.bodySize
		local back = A.body.Position.Z + B.Z / 2
		local headBack = A.head.Position.Z + A.headSize.Z / 2
		local headTop = A.head.Position.Y + A.headSize.Y / 2
		local y0 = A.body.Position.Y - B.Y / 2
		-- the trunk: narrow and a little thinner at the top, rising from the upper back (half sunk
		-- into it) straight up close behind the head and on past the head's top to the fork, so a
		-- short trunk shows between the ears under the crown from the front and the card view
		-- deeper than wide: from the back a narrow trunk, from the side one that stands proud of
		-- the back and leans on the back of the head (a thin pole clear of the head read as a staff)
		local tw, td = 0.34 * k, 0.5 * k
		local z = math.max(back - td * 0.3, headBack + td * 0.5 - 0.06)
		local foot = Vector3.new(0, y0 + B.Y * 0.56, z)
		local mid = Vector3.new(0, headTop - 0.05 * k, z)
		local fork = Vector3.new(0, headTop + 0.6 * k, z - 0.12 * k)
		Kit.seg(ctx, "Trunk", HC.deep, foot, mid, tw, "shiny", nil, td)
		Kit.seg(ctx, "Trunk", HC.deep, mid, fork, 0.26 * k, "shiny", nil, 0.36 * k)
		-- two short roots splaying down and out from the trunk's foot, half sunk into the back
		Kit.pair(function(s: number)
			Kit.seg(
				ctx,
				"Root",
				HC.bark:Lerp(HC.deep, 0.35),
				Vector3.new(s * 0.2 * k, foot.Y + 0.1 * k, back - 0.02),
				Vector3.new(s * 0.46 * k, foot.Y - 0.2 * k, back - 0.02),
				0.2 * k,
				"shiny"
			)
		end)
		-- the crown: a leader and two branches forking up and out, a big leaf crystal on each, the
		-- tips over them glowing (pointing up, not out: tips round a cluster read as a sun badge)
		Kit.pair(function(s: number)
			Kit.seg(
				ctx,
				"Branch",
				HC.deep,
				fork + Vector3.new(s * 0.04, -0.06, 0) * k,
				fork + Vector3.new(s * 0.62, 0.4, -0.16) * k,
				0.17 * k,
				"shiny"
			)
		end)
		-- the side leaves a little forward of the middle one, so the crown has depth from the side
		local gold, gold2 = Color3.fromHex("#F2BE3C"), Color3.fromHex("#FFD45C")
		local function leaf(name: string, at: Vector3, d: number, paint: Color3, finish: string?)
			Hallow.leaf(ctx, name, CFrame.new(fork + at * k), d * k, paint, finish)
		end
		leaf("Leaf", Vector3.new(0, 0.6, 0.12), 0.88, gold, "shiny")
		leaf("LeafTip", Vector3.new(0, 1.18, 0.12), 0.4, HC.glow)
		Kit.pair(function(s: number)
			leaf("Leaf", Vector3.new(s * 0.7, 0.46, -0.2), 0.62, gold2, "shiny")
			leaf("LeafTip", Vector3.new(s * 0.78, 0.9, -0.2), 0.3, HC.glow)
		end)
		-- the body turned too (a Mythic is the grandest of the five): big forepaws held on the
		-- tummy with gold claws, and a glowing gem on the chest under the chin
		for _, arm in leftOf(ctx, "Arm") do
			Kit.pair(function(s: number)
				local cf = sideFrame(arm, s)
				local paw = cf * Vector3.new(0, arm.Size.Y / 2 - arm.Size.X * 0.2, 0)
				local hand = CFrame.new(paw + Vector3.new(0, -0.02, -0.08))
				Kit.box(ctx, "Hand", "b", hand, Vector3.new(0.68, 0.5, 0.56), nil)
				Kit.box(ctx, "Claw", HC.vein, hand * CFrame.new(0, -0.12, -0.3), Vector3.new(0.6, 0.18, 0.1), "shiny")
			end)
		end
		local origin = A.body * Vector3.new(0, B.Y * 0.2, 0)
		local p, n = Kit.exit(Kit.shells(ctx, { "Body", "Belly" }), origin, A.body.LookVector)
		if p and n then
			Hallow.gem(ctx, "ChestGem", Hallow.frame(p :: Vector3, n :: Vector3, Vector3.yAxis), 0.5, {
				paint = HC.vein,
				glowPaint = HC.glow,
			})
		end
	end,
}

return handlers
