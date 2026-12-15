--!strict
-- Fx of rev 148 batch B2 (BST-04, the golems and the armoured Scar beasts: Cobble Golem, Ironclad
-- Golem, Shardling, Radiant Sentinel, Shieldhorn; docs/notes/BESTIARY-148.md §2-§3). One handler per fx
-- id, as in PetParts/Fx (stages pre, shape, post); PetParts/Fx loads this table and refuses an id it
-- already has.
--
-- The three golems stand on the `golem` plan (PetParts/PlansGolem) and place their pieces on the frames
-- it records in ctx.flags.golem (left limb pieces; the right ones are their mirror images). Family cues
-- shared with the Forge Golem Pup: a glowing core or seams, square fists, a small head on a big body.
-- The Scar's three (Shardling, Radiant Sentinel, Shieldhorn) carry the Hallow crystal, gem and gold of
-- PetParts/Hallow. Everything is mirrored (Kit.pair) or on the centre line.

local Hallow = require(script.Parent.Hallow)
local Kit = require(script.Parent.Kit)
local PlansGolem = require(script.Parent.PlansGolem)

type Ctx = Kit.Ctx
type Anatomy = Kit.Anatomy
type Golem = PlansGolem.Golem

local V, R = Kit.V, Kit.R
local box, pair, seg = Kit.box, Kit.pair, Kit.seg
local hex = Color3.fromHex
local HC = Hallow.C

local handlers: { [string]: Kit.FxHandler } = {}

local function golemOf(ctx: Ctx): Golem
	local g = ctx.flags.golem
	assert(g, `PetParts/FxGolem: {ctx.speciesId} uses a golem fx without the golem plan`)
	return g :: Golem
end

-- a left-side point or frame on side `s` (its mirror image on the right)
local function side(v: Vector3, s: number): Vector3
	return if s < 0 then v else Vector3.new(-v.X, v.Y, v.Z)
end

local function sideCf(cf: CFrame, s: number): CFrame
	return if s < 0 then cf else Kit.mirror(cf)
end

-- the head and body scales of PetParts/Fx (sizes of extras)
local function hk(A: Anatomy): number
	return math.min(A.headSize.X, A.headSize.Y) / 1.2
end

-- Cobble Golem (Forge, Common): a stout golem of stacked pebbles (a chest stone on a hip stone, a
-- little head stone on top) held together by thin glowing ember seams at the joints: a ring under the
-- head, one between the chest and the hips and one round each wrist over the fist. Each ring is a thin
-- neon band a little wider than the piece it wraps, so it reads as a glowing line between two stones
local SEAM = 0.08
handlers.cobble_seams = {
	pre = function(ctx: Ctx)
		-- cream eye frames, as the Forge Golem Pup has (round 1: eye contrast 4.7:1 on the grey stone),
		-- narrow enough to stay inside the head; the smile up off the neck seam (round 2: a bow tie)
		ctx.flags.eyeRim = Kit.C.rim
		ctx.flags.eyeRimGrow = 0.2
		ctx.flags.mouthY = -0.5
	end,
	post = function(ctx: Ctx, _A: Anatomy)
		local g = golemOf(ctx)
		local top = g.torso.Position.Y + g.torsoSize.Y / 2
		local hs = g.headSize
		local hp = g.head.Position
		box(ctx, "Seam", "a", CFrame.new(hp.X, top + 0.035, hp.Z), Vector3.new(hs.X + 0.06, SEAM, hs.Z + 0.06), "neon")
		local waist, ws = g.waist, g.waistSize
		if waist and ws then
			local y = g.torso.Position.Y - g.torsoSize.Y / 2 - 0.03
			local wp = waist.Position
			box(ctx, "Seam", "a", CFrame.new(wp.X, y, wp.Z), Vector3.new(ws.X + 0.06, SEAM, ws.Z + 0.06), "neon")
		end
		pair(function(s: number)
			local wrist = side(g.armBottom, s) + Vector3.new(0, 0.03, 0)
			box(ctx, "Seam", "a", CFrame.new(wrist), Vector3.new(g.arm + 0.08, SEAM, g.arm + 0.08), "neon")
		end)
	end,
}

-- Ironclad Golem (Forge, Legendary) -----------------------------------------------------------------
local IRON_DARK = hex("#2E3138")
local RIVET = hex("#B0B6BF")
local SMOKE = hex("#C9C6C2")

-- a light iron face plate on the front of the dark head (the dark iron shows round it as a helmet),
-- the eyes in cream frames standing out in front of it and a small smile on it under them
-- the smile's width (head factor): its ends stay clear of the frames' lower inner corners
local IRONCLAD_SMILE = 0.26
-- The ends stand 0.025 prouder than the bar and start 0.015 above its foot, so no face of an end
-- lies in a face of the short bar (the pet audit counted those as coincident surfaces).
local function smileOn(ctx: Ctx, at: CFrame, w: number)
	local stroke = 0.07
	box(ctx, "Mouth", "eye", at, Vector3.new(w - 2 * stroke, stroke, 0.09))
	pair(function(s: number)
		box(
			ctx,
			"Mouth",
			"eye",
			at * CFrame.new(s * (w / 2 - stroke / 2), stroke * 0.5 + 0.0075, -0.02),
			Vector3.new(stroke, stroke * 2 - 0.015, 0.1)
		)
	end)
end

handlers.ironclad_face = {
	pre = function(ctx: Ctx)
		ctx.flags.eyeRim = Kit.C.rim
		-- 0.28: at 0.2 the frames hid behind the lifted eyes (round 3: no cream showed)
		ctx.flags.eyeRimGrow = 0.28
		-- even frames (Codex blind eye review 2026-12-10: the guard grew their outer sides)
		ctx.flags.eyeFrameSnug = true
		ctx.flags.eyeLift = 0.05
		ctx.flags.noMouth = true
	end,
	shape = function(ctx: Ctx, A: Anatomy)
		local S = A.headSize
		local c = Kit.stepOf(S)
		local y0, y1 = -(S.Y / 2 - c) + 0.08, S.Y / 2 - c - 0.02
		local at = A.head * CFrame.new(0, (y0 + y1) / 2, -S.Z / 2)
		-- 0.75 wide (0.82 before the Codex blind eye review 2026-12-10): the plate's sides pass under
		-- the eyes, clear of their edges and their frames' edges, so the eyes sit where the plan draws
		-- them and their frames stay even (at 0.82 the guard moved the eyes out and the head's sides
		-- grew the frames' outer edges)
		box(ctx, "FacePlate", "s", at, Vector3.new(S.X * 0.75, y1 - y0, 0.08))
		ctx.flags.facePlateBottom = y0
	end,
	post = function(ctx: Ctx, A: Anatomy)
		local S = A.headSize
		local e = A.eyes[1]
		local eyeBottom = A.head:PointToObjectSpace(e.cf.Position).Y - 0.64 * e.d
		local y = math.max(eyeBottom - 0.12, (tonumber(ctx.flags.facePlateBottom) or -S.Y / 2) + 0.08)
		smileOn(ctx, A.head * CFrame.new(0, y, -S.Z / 2 - 0.05), IRONCLAD_SMILE * hk(A))
	end,
}

-- the furnace belly: a dark iron firebox set into the front of the torso, its glowing fire behind three
-- dark grate bars, and a dark hood over it
handlers.ironclad_furnace = {
	post = function(ctx: Ctx, _A: Anatomy)
		local g = golemOf(ctx)
		local B = g.torsoSize
		local front = g.torso * CFrame.new(0, -0.14 * B.Y, -B.Z / 2)
		local w, h = B.X * 0.5, B.Y * 0.4
		box(ctx, "Firebox", IRON_DARK, front * CFrame.new(0, 0, -0.02), Vector3.new(w, h, 0.16))
		box(ctx, "Fire", "a", front * CFrame.new(0, -0.02, -0.08), Vector3.new(w - 0.16, h - 0.18, 0.1), "neon")
		Kit.sides({ Vector3.new(0, 0, 0), Vector3.new(w * 0.26, 0, 0) }, function(d: Vector3)
			box(ctx, "Grate", IRON_DARK, front * CFrame.new(d.X, -0.02, -0.14), Vector3.new(0.08, h - 0.16, 0.08))
		end)
		box(ctx, "Hood", IRON_DARK, front * CFrame.new(0, h / 2 + 0.04, -0.1), Vector3.new(w + 0.16, 0.12, 0.26))
	end,
}

-- rivets: bright cubes on the chest's upper corners
handlers.ironclad_rivets = {
	post = function(ctx: Ctx, _A: Anatomy)
		local g = golemOf(ctx)
		local B = g.torsoSize
		pair(function(s: number)
			local chest = g.torso * CFrame.new(s * B.X * 0.33, B.Y * 0.3, -B.Z / 2 - 0.03)
			box(ctx, "Rivet", RIVET, chest, Vector3.new(0.15, 0.15, 0.12), "shiny")
		end)
	end,
}

-- a little chimney on each shoulder, set back near its back edge: a short thick dark iron stack with
-- a wider cap and one small puff of smoke sitting on its mouth, offset back (nothing floats). Round 1:
-- tall stacks with a stack of smoke read as raised arms from the front
handlers.ironclad_chimneys = {
	post = function(ctx: Ctx, _A: Anatomy)
		local g = golemOf(ctx)
		local Sh = g.shoulderSize
		pair(function(s: number)
			local base = sideCf(g.shoulder, s) * CFrame.new(s * Sh.X * 0.08, Sh.Y / 2, Sh.Z * 0.3)
			local h = 0.4
			box(ctx, "Chimney", IRON_DARK, base * CFrame.new(0, h / 2 - 0.06, 0), Vector3.new(0.36, h, 0.36))
			box(ctx, "ChimneyCap", IRON_DARK, base * CFrame.new(0, h - 0.1, 0), Vector3.new(0.46, 0.1, 0.46))
			box(ctx, "Smoke", SMOKE, base * CFrame.new(s * 0.02, h + 0.06, 0.12), Vector3.new(0.3, 0.26, 0.3))
		end)
	end,
}

-- a lighter iron plate on its back (round 1: from behind, the dark head and body merged into one slab)
handlers.ironclad_backplate = {
	post = function(ctx: Ctx, _A: Anatomy)
		local g = golemOf(ctx)
		local B = g.torsoSize
		local back = g.torso * CFrame.new(0, B.Y * 0.04, B.Z / 2 + 0.02)
		box(ctx, "BackPlate", "s", back, Vector3.new(B.X * 0.62, B.Y * 0.56, 0.1))
	end,
}

-- Radiant Sentinel (Radiant Scar, Epic, inner part) -------------------------------------------------
-- the heart's glow a warmer gold than the brief's #FFF1B8 (round 1: that pale neon rendered white)
local CORE_GLOW = hex("#FFD76A")

-- the stepped helm: a gold band round the top of the head, clear above the eyes, a narrower stone step
-- on top and a small gold crest along the middle (one wedge, its triangle seen from the side). The eyes
-- are warm: dark, in cream frames (the family cue of the Forge Golem Pup), with a small smile well
-- under them (round 1: eyes pushed down by the band met the smile's ends and read as a dark mask; gold
-- frames joined the gold band into a visor)
handlers.sentinel_helm = {
	pre = function(ctx: Ctx)
		ctx.flags.hatLine = 0.33
		ctx.flags.eyeRim = Kit.C.rim
		ctx.flags.eyeRimGrow = 0.22
		ctx.flags.mouth = 0.32
		ctx.flags.mouthY = -0.75
	end,
	post = function(ctx: Ctx, A: Anatomy)
		local S = A.headSize
		local bandH = S.Y * 0.14
		local band = A.head * CFrame.new(0, S.Y / 2 - 0.04 - bandH / 2, 0)
		box(ctx, "HelmBand", "a", band, Vector3.new(S.X + 0.08, bandH, S.Z + 0.08), "shiny")
		local stepH = S.Y * 0.2
		local stepCf = A.head * CFrame.new(0, S.Y / 2 + stepH / 2 - 0.06, 0.02)
		box(ctx, "HelmTop", "b", stepCf, Vector3.new(S.X * 0.66, stepH, S.Z * 0.66))
		-- one wedge on the centre line, its triangle seen from the side (Sanctum part budget)
		local crestH = 0.42 * hk(A)
		local crest = stepCf * CFrame.new(0, stepH / 2 + crestH / 2 - 0.04, 0)
		Kit.wedge(ctx, "Crest", "a", crest, Vector3.new(0.16, crestH, S.Z * 0.5), "shiny")
	end,
}

-- the glowing heart: a big gold-framed gem in the middle of the chest. No arm veins (round 2: hairline
-- strips lost at phone size; the Sanctum zone's part budget, GAME_SPEC §13): the gold is the helm band,
-- the crest and the heart's frame
handlers.sentinel_core = {
	post = function(ctx: Ctx, _A: Anatomy)
		local g = golemOf(ctx)
		local B = g.torsoSize
		local at = Kit.onSurf(g.torso, B, V(0, 0.08, 1) * B, 0.0, g.torsoBevel)
		Hallow.gem(ctx, "Heart", at, 0.74, { paint = "a", glowPaint = CORE_GLOW, thick = 0.12 })
	end,
}

-- a Hallow crystal growing out of each broad shoulder plate: a short, wide blade leaning out, its point
-- glowing (round 2: tall thin spikes read as horns or little wings)
handlers.sentinel_crystals = {
	post = function(ctx: Ctx, _A: Anatomy)
		local g = golemOf(ctx)
		local Sh = g.shoulderSize
		pair(function(s: number)
			local sh = sideCf(g.shoulder, s)
			local root = (sh * CFrame.new(s * Sh.X * 0.12, Sh.Y / 2, 0)).Position
			local out = Vector3.new(s, 0, 0)
			local tall = Hallow.frame(root, Vector3.new(s * 0.3, 1, 0.1), out)
			Hallow.blade(ctx, "Crystal", tall, 0.72, 0.52, { glow = true, stagger = 0.02 })
		end)
	end,
}

-- Shardling (Radiant Scar, Uncommon) -----------------------------------------------------------------
local QUARTZ_RIM = hex("#F1E6CC")
-- the heart a deeper amber than the brief's #FFD86A: seen through the quartz that read as pale cream
local HEART = hex("#FFAA2E")
local CRYSTAL = HC.crystal
local QUARTZ = {
	-- the torso: clear quartz round the heart, its core box (the top and bottom step) clearest, as the
	-- heart shows through both boxes (round 1: at 0.55 each the two layers hid the heart in every view)
	Body = 0.6,
	BodyCore = 0.82,
	-- the head and legs a lightly see-through quartz, so the whole critter is one material
	Head = 0.25,
	HeadCore = 0.25,
	Leg = 0.25,
}

-- a pale quartz critter you can see into: a big glowing gold heart cube in the middle of its clear
-- body; the head and legs a lightly see-through quartz, the eyes dark in cream frames
handlers.shardling_core = {
	pre = function(ctx: Ctx)
		ctx.flags.eyeRim = QUARTZ_RIM
		ctx.flags.eyeRimGrow = 0.3
	end,
	post = function(ctx: Ctx, A: Anatomy)
		for _, rec in ctx.recs do
			local t = QUARTZ[(string.gsub(rec.part.Name, "%d+$", ""))]
			if t then
				rec.part.Transparency = t
				rec.part.Reflectance = 0.05
				rec.finish = "glass"
			end
		end
		local B = A.bodySize
		-- square to the body, as big as fits inside its inner box
		local d = math.min(B.X, B.Y) * 0.68
		-- a little behind the middle, so from the front it is not a glowing mouth under the eyes
		local back = math.max(0, math.min(B.Z * 0.12, (B.Z - d) / 2 - Kit.stepOf(B) - 0.05))
		box(ctx, "Heart", HEART, A.body * CFrame.new(0, -0.02, back), Vector3.new(d, d, d), "neon")
	end,
}

-- two little crystal wedges for ears, leaning out from the top corners of its head (round 1: a prism
-- and tip read as a thin post from the side; one wedge each also keeps the Sanctum zone's part budget)
handlers.shardling_ears = {
	post = function(ctx: Ctx, A: Anatomy)
		local S = A.headSize
		local k = hk(A)
		pair(function(s: number)
			local root = A.head * Vector3.new(s * S.X * 0.3, S.Y / 2 - 0.04, S.Z * 0.08)
			local out = (A.head.UpVector + A.head.RightVector * s * 0.35).Unit
			Kit.spikeAt(ctx, "EarCrystal", CRYSTAL, root, out, A.head, 0.6 * k, 0.4 * k, "shiny")
		end)
	end,
}

-- A pair of bright quartz blades fans out behind the ears, with the small
-- central crystal trailing them at the rump.
handlers.shardling_crystals = {
	post = function(ctx: Ctx, A: Anatomy)
		local B = A.bodySize
		pair(function(s: number)
			local root = A.body * Vector3.new(s * 0.28, B.Y / 2, B.Z * 0.12)
			local fan = Hallow.frame(root, Vector3.new(s * 0.31, 1, 0.32), Vector3.new(0, 0, -1))
			Hallow.blade(ctx, "Crystal", fan, 1.08, 0.62, { paint = HC.vein, depth = 0.29 })
		end)
		local p = Kit.surf(A.body, B, Vector3.new(0, B.Y / 2, 0.42 * B.Z))
		local at = Hallow.frame(p, Vector3.new(0, 1, 0.25), Vector3.new(0, 0, -1))
		Hallow.blade(ctx, "Crystal", at, 0.58, 0.36, { paint = HC.vein, glow = true, depth = 0.36 * 0.7 })
	end,
}

-- Shieldhorn (Radiant Scar, Legendary) ---------------------------------------------------------------
local HORN = hex("#F4EAD2")
local GEM = hex("#FFF1B8")
-- a frame looking up, for Kit.spikeAt (its back is -LookVector): a spike built on it keeps its flat
-- back facing down and its slope up
local DOWN_BACK = CFrame.fromMatrix(Vector3.zero, Vector3.xAxis, Vector3.zAxis)

-- the face: big eyes in cream frames over a short square snout of plain hide, the nose horn near its
-- tip. No beak (not in the brief): round 2's cream muzzle with a dark nose read as a pug or a bear next
-- to the Guardian Lion Pup; round 3's beak wedge sloping down to a point under the snout read as a
-- tooth or a fang; round 4 dev: an ivory block on the snout's end read as a cream muzzle again
handlers.shieldhorn_beak = {
	pre = function(ctx: Ctx)
		ctx.flags.eyeRim = Kit.C.rim
		ctx.flags.eyeRimGrow = 0.22
	end,
	shape = function(ctx: Ctx, A: Anatomy)
		A.eyeScale = 1.34
		A.eyeSpread = 0.56
		A.eyeY = 0.18
		local S = A.headSize
		local k = hk(A)
		local face = A.head * CFrame.new(0, -S.Y * 0.31, -S.Z / 2)
		local snout = Vector3.new(S.X * 0.5, S.Y * 0.36, 0.55 * k)
		box(ctx, "Snout", "b", face * CFrame.new(0, 0, -snout.Z / 2 + 0.06), snout)
		local front = -snout.Z + 0.06
		A.nose = (face * CFrame.new(0, snout.Y / 2 - 0.04, front * 0.72)).Position
	end,
}

-- the shield frill: a wide, tall plate standing almost upright on the back of the head and rising well
-- above it, its outline stepped round: a gold rim one step bigger than a pale stone face set into it,
-- the stone's front a little proud of the gold's and its back inside it. Each colour is three slabs
-- edge to edge (a wide middle and a narrower one above and below, touching but not overlapping), so
-- from the side each is one flat slab. Ivory knobs along its top and a glowing gem in its face above
-- the head. Round 1: a thin board hinged at the head read as a chest lid from behind; round 2: a plate
-- centred on the head, framing it on both sides, read as a mane; round 3: two crossed slabs per colour
-- (of different depths) showed as staggered slats from the side; round 4 dev: one plain rectangle
-- read as a framed picture
handlers.shieldhorn_frill = {
	post = function(ctx: Ctx, A: Anatomy)
		local S = A.headSize
		local W, H = S.X * 1.7, S.Y * 1.5
		local c = math.min(W, H) * 0.22
		local t = 0.4
		local rim = 0.16
		local proud = 0.05
		local at = A.head * CFrame.new(0, S.Y * 0.22, S.Z / 2 - 0.02) * R(9, 0, 0) * CFrame.new(0, H * 0.36, 0)
		local rimAt = at * CFrame.new(0, 0, 0.05)
		-- the stone face: front `proud` ahead of the rim's front, back 0.06 inside the rim's back
		local z0, z1 = 0.05 - t / 2 - proud, 0.05 + t / 2 - 0.06
		local function stepped(
			name: string,
			paint: Kit.Paint,
			cf: CFrame,
			w: number,
			h: number,
			d: number,
			finish: Kit.Finish,
			ends: { number }
		)
			local mid = h - 2 * c
			box(ctx, name, paint, cf, Vector3.new(w, mid, d), finish)
			for _, y in ends do
				box(ctx, name, paint, cf * CFrame.new(0, y * (mid + c) / 2, 0), Vector3.new(w - 2 * c, c, d), finish)
			end
		end
		stepped("FrillRim", "a", rimAt, W + 2 * rim, H + 2 * rim, t, "shiny", { 1, -1 })
		-- the stone's lower step would sit behind the head (the gold one shows from behind): left out
		-- for the Sanctum part budget
		stepped("Frill", "s", at * CFrame.new(0, 0, (z0 + z1) / 2), W, H, z1 - z0, nil, { 1 })
		local k = hk(A)
		-- a knob's depth (1.1 x its width) stays inside the rim's
		local kw = math.min(0.3 * k, t / 1.1 - 0.04)
		local top = H / 2 + rim - 0.06
		Kit.spikeAt(
			ctx,
			"FrillKnob",
			HORN,
			(rimAt * CFrame.new(0, top, 0)).Position,
			at.UpVector,
			at,
			0.34 * k,
			kw,
			"shiny"
		)
		pair(function(s: number)
			local p = (rimAt * CFrame.new(s * (W / 2 - c) * 0.78, top, 0)).Position
			local out = (at.UpVector + at.RightVector * s * 0.35).Unit
			Kit.spikeAt(ctx, "FrillKnob", HORN, p, out, at, 0.3 * k, kw, "shiny")
		end)
		local gemAt = at
			* CFrame.new(0, H * 0.2, z0)
			* CFrame.fromMatrix(Vector3.zero, Vector3.xAxis, -Vector3.zAxis, Vector3.yAxis)
		Hallow.gem(ctx, "FrillGem", gemAt, 0.56, { paint = "a", glowPaint = GEM })
		-- the rim's middle, where the neck guard (shieldhorn_plates) meets the shield
		ctx.flags.frillRim = rimAt.Position
	end,
}

-- three ivory horns, single wedges: two long brow horns from the top of the head pointing forwards
-- over the eyes, and a short one on the snout (round 2: short brow horns read as ears and the nose
-- horn was lost at card size; round 3: brow horns rising steeply crossed the frill as an X from the
-- front, so they point mostly forwards and come from the head)
handlers.shieldhorn_horns = {
	post = function(ctx: Ctx, A: Anatomy)
		local S = A.headSize
		local k = hk(A)
		pair(function(s: number)
			-- from the top of the head over the eyes (round 4: from the outer corners, spread outwards, they
			-- crossed the frill from the front; an early dev check had horns on the face over the eyes
			-- reading as frowning brows, so they stand on the top face)
			local base = A.head * Vector3.new(s * S.X * 0.3, S.Y / 2 - 0.04, -S.Z * 0.18)
			local out = (A.head.UpVector * 0.4 + A.head.LookVector * 0.91 + A.head.RightVector * s * 0.06).Unit
			-- the flat back down (the slope on top): from the side a point rising forwards, from the
			-- front a short stub over the eye instead of a fin across the frill
			Kit.spikeAt(ctx, "Horn", HORN, base, out, A.head.Rotation * DOWN_BACK, 0.85 * k, 0.3 * k, "shiny")
		end)
		-- short and leaning forwards, so it stays clear of the far eye in the card view
		local out = (A.head.UpVector * 0.62 + A.head.LookVector * 0.78).Unit
		Kit.spikeAt(ctx, "NoseHorn", HORN, A.nose, out, A.head, 0.4 * k, 0.28 * k, "shiny")
	end,
}

-- the armour: a pale stone neck guard (a wedge from the shield's back sloping down onto the back, so
-- the shield grows out of the neck; round 1-2: an empty space under a shield standing on a flat back
-- read as an open lid from behind), two crystal wedges along the spine and a short, thick stone tail.
-- Few parts: the Sanctum zone's 36-block budget (GAME_SPEC §13)
handlers.shieldhorn_plates = {
	post = function(ctx: Ctx, A: Anatomy)
		local B = A.bodySize
		local S = A.headSize
		local top = A.body * CFrame.new(0, B.Y / 2, 0)
		local rc: Vector3 = ctx.flags.frillRim or (A.head * Vector3.new(0, S.Y / 2, S.Z / 2))
		local y0 = top.Position.Y - 0.08
		local y1 = math.min(rc.Y - 0.1, y0 + B.Y * 0.9)
		local zf = rc.Z - 0.02
		local L = B.Z * 0.42
		local h = y1 - y0
		Kit.wedge(
			ctx,
			"NeckGuard",
			"s",
			CFrame.new(0, y0 + h / 2, zf + L / 2) * R(0, 180, 0),
			Vector3.new(S.X * 0.8, h, L)
		)
		local n = Vector3.new(0, L, h).Unit
		local onSlope = Vector3.new(0, y1 - 0.5 * h, zf + 0.5 * L) - n * 0.04
		Kit.spikeAt(ctx, "Crystal", HC.crystal, onSlope, Vector3.new(0, 1, 0.3).Unit, A.body, 0.5, 0.36, "neon")
		local backZ = (A.body * Vector3.new(0, 0, B.Z / 2)).Z
		local rump = Vector3.new(0, top.Position.Y - 0.04, (zf + L + backZ) / 2)
		Kit.spikeAt(ctx, "Crystal", HC.crystal, rump, Vector3.new(0, 1, 0.25).Unit, A.body, 0.38, 0.32, "shiny")
		local base = A.tailBase.Position
		local tip = base + Vector3.new(0, -0.22, 0.62)
		seg(ctx, "Tail", "s", base - Vector3.new(0, 0, 0.2), tip, 0.5)
	end,
}

return handlers
