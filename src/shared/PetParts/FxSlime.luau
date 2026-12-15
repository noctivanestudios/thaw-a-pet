--!strict
-- Fx of rev 148 batch A (BST-01, the slimes: Tidepool, Sap, Glowcap, Crowned, Frost and Gilded
-- Slime; docs/notes/BESTIARY-148.md §3): the zone toppers. One handler per fx id, as in PetParts/Fx
-- (stages pre, shape, post); PetParts/Fx loads this table and refuses an id it already has, so every
-- id here starts with "slime_".
--
-- The six share one body (Plans.blob with `p.slime`: a glass gumdrop round a darker heart, a dome
-- and a puddle) and are told apart by the shell colour, the body's proportions and one topper each,
-- standing on the dome (ctx.flags.slimeTop / slimeTopSize; the head's top on any other plan). The
-- toppers are big enough to change the silhouette at phone size (BST-01 round 1: at 1x they read
-- only as colour). Every piece is mirrored or on the centre line (Kit.pair, Kit.sides) and sunk into
-- what it stands on.

local Kit = require(script.Parent.Kit)
local Hallow = require(script.Parent.Hallow)

type Ctx = Kit.Ctx
type Anatomy = Kit.Anatomy
type Paint = Kit.Paint

local R = Kit.R
local box, pair = Kit.box, Kit.pair
local hex = Color3.fromHex

local handlers: { [string]: Kit.FxHandler } = {}

-- toppers' size on a plain slime's dome (1 = the round-1 size)
local TOPPER = 1.3

-- The top centre of the part a topper stands on (the slime's dome, else the head), that part's
-- size and a size factor for toppers.
local function topOf(ctx: Ctx, A: Anatomy): (CFrame, Vector3, number)
	local host, S = A.head, A.headSize
	local cf, size = ctx.flags.slimeTop, ctx.flags.slimeTopSize
	if typeof(cf) == "CFrame" and typeof(size) == "Vector3" then
		host, S = cf, size
	end
	local k = math.clamp(math.min(S.X, S.Z) / 1.5, 0.5, 1.6) * TOPPER
	return host * CFrame.new(0, S.Y / 2, 0), S, k
end

-- A drip running down a flank of the body from its top edge, `f` forwards of the middle as a share
-- of the half length: a thin run, a drop at its end and a smaller tip under the drop (the drop
-- tapers to a rounded point), lying flat on the side face (sap, honey).
local function sideDrip(ctx: Ctx, A: Anatomy, paint: Paint, s: number, f: number, len: number, finish: Kit.Finish)
	local B = A.bodySize
	local c = Kit.stepOf(B, 0.16)
	local edge = A.body * CFrame.new(s * B.X / 2, B.Y / 2 - c, -f * B.Z / 2)
	-- flat on the face (judge round 1: a thicker drip stood out of the outline like a handle)
	box(ctx, "Drip", paint, edge * CFrame.new(0, (0.05 - len) / 2, 0), Vector3.new(0.08, len + 0.05, 0.16), finish)
	box(ctx, "DripDrop", paint, edge * CFrame.new(0, -len - 0.02, 0), Vector3.new(0.1, 0.22, 0.28), finish)
	box(ctx, "DripTip", paint, edge * CFrame.new(0, -len - 0.17, 0), Vector3.new(0.09, 0.1, 0.14), finish)
end

-- Tidepool Slime (Coral): a pink scallop standing on its hinge at the back of the dome (five ribs
-- fanning out of a stepped hinge, the middle pair lighter and standing proud as ridges) and an
-- orange starfish standing against the shell's front, facing forwards.
handlers.slime_tide_shell = {
	post = function(ctx: Ctx, A: Anatomy)
		-- Two little breaking waves curl back over the pool at the sides.
		local edge = A.bodySize.X / 2
		pair(function(s: number)
			local lip = A.body * CFrame.new(s * edge, -0.27, 0.14)
			box(
				ctx,
				"Wave",
				"b",
				lip * CFrame.new(s * 0.23, 0, 0) * R(0, 0, s * 25),
				Vector3.new(0.92, 0.47, 1.14),
				"glass"
			)
			box(
				ctx,
				"Wave",
				"b",
				lip * CFrame.new(s * 0.52, 0.39, 0.04) * R(0, 0, -s * 13),
				Vector3.new(0.36, 0.63, 0.85),
				"glass"
			)
			box(ctx, "Foam", "a", lip * CFrame.new(s * 0.42, 0.71, 0.04), Vector3.new(0.46, 0.19, 0.67))
		end)
		local top, _, k = topOf(ctx, A)
		local hinge = top * CFrame.new(0, 0.05 * k, 0.2 * k) * R(14, 0, 0)
		local light = hex("#FFC6D3")
		-- r2 (review: the blades cut into each other at the base): the fan is spread wider, each rib
		-- starts a little out from the hinge, and the stepped hinge (the shell's ears and the boss
		-- over them) covers the stretch where neighbouring ribs still overlap, front and back
		local function rib(angle: number, len: number, z: number, paint: Paint)
			local at = hinge * R(0, 0, -angle) * CFrame.new(0, 0.08 * k + len / 2, z * k)
			box(ctx, "ShellRib", paint, at, Vector3.new(0.17 * k, len, 0.16 * k))
		end
		-- rib, hinge, boss and star faces are kept 0.03 k apart in depth (clear of the z-fight guard)
		rib(0, 0.62 * k, 0, "a")
		pair(function(s: number)
			rib(s * 35, 0.57 * k, -0.03, light)
		end)
		pair(function(s: number)
			rib(s * 68, 0.45 * k, 0.03, "a")
		end)
		box(ctx, "ShellHinge", "a", hinge * CFrame.new(0, 0.06 * k, 0), Vector3.new(0.64, 0.27, 0.34) * k)
		box(ctx, "ShellBoss", "a", hinge * CFrame.new(0, 0.16 * k, 0), Vector3.new(0.36, 0.3, 0.28) * k)
		-- the starfish (r2, review: lying flat on the dome it could not be seen from the front):
		-- standing in the shell's plane against the front of the hinge, one arm up, the two lower arms
		-- sunk into the dome; a raised middle and five arms behind it
		local star = hex("#FFB36B")
		local face = hinge * CFrame.new(0, 0.15 * k, -0.15 * k)
		box(ctx, "Starfish", star, face * CFrame.new(0, 0, -0.02 * k), Vector3.new(0.22, 0.22, 0.16) * k)
		local function arm(deg: number)
			local a = math.rad(deg)
			local d = Vector3.new(math.sin(a), math.cos(a), 0)
			box(
				ctx,
				"StarArm",
				star,
				face * CFrame.new(d * 0.17 * k - Vector3.new(0, 0, 0.025 * k)) * R(0, 0, -deg),
				Vector3.new(0.12 * k, 0.27 * k, 0.07 * k)
			)
		end
		arm(0)
		pair(function(s: number)
			arm(s * 72)
		end)
		pair(function(s: number)
			arm(s * 144)
		end)
	end,
}

-- Sap Slime (Pine): a pine cone stuck upright in its sticky top (five stacked blocks, egg-shaped,
-- dark and light scales by turns, every light one turned), a cluster of pine needles fanning out
-- low behind it on each side and a drip of translucent amber sap running down each flank.
handlers.slime_sap_sprig = {
	post = function(ctx: Ctx, A: Anatomy)
		-- Sap pools in thick lobes, tapering as it climbs each flank.
		local B = A.bodySize
		pair(function(s: number)
			local foot = A.body * CFrame.new(s * (B.X / 2 - 0.07), -B.Y / 2, 0.24)
			Kit.wedge(
				ctx,
				"SapFlow",
				"b",
				foot * CFrame.new(s * 0.2, 0.6, 0) * R(0, -s * 90, 0),
				Vector3.new(0.92, 1.16, 0.66),
				"glass"
			)
			box(ctx, "SapPool", "b", foot * CFrame.new(s * 0.34, 0.14, 0.04), Vector3.new(0.69, 0.32, 1.19), "glass")
		end)
		local top, _, k = topOf(ctx, A)
		local cone = top * CFrame.new(0, -0.08 * k, -0.02 * k) * R(-6, 0, 0)
		-- r2 (review: at 64 px a brown stack narrowing upwards on a brown body read as a dropping):
		-- a dark cone, widest a third of the way up like a real one, with a thin light row of scales
		-- turned 45 degrees between its tiers, their tips standing out at the front, back and sides
		-- (four broad light and dark bands read as a little head with a visor)
		-- (r2 round 2: paler rows made a striped beehive at 64 px)
		local dark, light = hex("#5A361A"), hex("#C68B54")
		local tiers = {
			{ w = 0.26, h = 0.13, turn = 0, paint = dark },
			{ w = 0.42, h = 0.07, turn = 45, paint = light },
			{ w = 0.4, h = 0.15, turn = 0, paint = dark },
			{ w = 0.4, h = 0.07, turn = 45, paint = light },
			{ w = 0.33, h = 0.14, turn = 0, paint = dark },
			{ w = 0.3, h = 0.06, turn = 45, paint = light },
			{ w = 0.18, h = 0.12, turn = 0, paint = dark },
		}
		local y = 0
		for _, t in tiers do
			box(
				ctx,
				"PineCone",
				t.paint,
				cone * CFrame.new(0, (y + t.h / 2) * k, 0) * R(0, t.turn, 0),
				Vector3.new(t.w, t.h, t.w) * k
			)
			y += t.h - 0.01
		end
		-- the sprig: a cluster of three needles a side, fanning out sideways and back from the cone's
		-- foot and lying low on the dome (judge round 1: needles fanning up round the cone read as a
		-- pineapple's crown; r2 review: two thin bars read as a skewer)
		local up = top.UpVector
		pair(function(s: number)
			local root = (top * CFrame.new(s * 0.06 * k, 0.03 * k, 0.04 * k)).Position
			for i, turn in { -17, 0, 17 } do
				local a = math.rad(23 + turn)
				local dir = (top:VectorToWorldSpace(Vector3.new(s * math.cos(a), 0, math.sin(a))) + up * 0.22).Unit
				local len = (if i == 2 then 0.6 else 0.5) * k
				-- each needle at its own height (a half thickness apart), so where the three meet
				-- their faces do not lie in one plane
				local lift = up * (({ 0, 0.035, -0.035 })[i] * k)
				box(
					ctx,
					"PineNeedle",
					if i == 2 then hex("#5E9A4A") else "a",
					Kit.facing(root + lift + dir * (len / 2), dir, up),
					Vector3.new(0.12 * k, 0.07 * k, len)
				)
			end
		end)
		-- translucent amber sap (r2 review: dark brown flank drips read as handles or sticks)
		pair(function(s: number)
			sideDrip(ctx, A, hex("#D9861F"), s, 0.35, 0.5, "glass")
		end)
	end,
}

-- Glowcap Slime (Grotto): a little mushroom growing from the top of its head: a thick cream stem
-- and a glowing teal cap stepped like a dome (a thin wide rim, a body and a crown, each narrower)
-- with pale spots on top, on its sides and at the back.
handlers.slime_glowcap = {
	post = function(ctx: Ctx, A: Anatomy)
		-- A bell-shaped jelly with a lobed hem under a spreading mushroom.
		pair(function(s: number)
			local foot = A.body * CFrame.new(s * 0.64, -A.bodySize.Y / 2 + 0.18, 0)
			box(ctx, "JellyLobe", "b", foot * CFrame.new(0, 0, -0.57), Vector3.new(0.62, 0.49, 0.76), "glass")
			box(ctx, "JellyLobe", "b", foot * CFrame.new(0, 0.01, 0.48), Vector3.new(0.54, 0.51, 0.7), "glass")
			box(
				ctx,
				"Gill",
				"a",
				A.body * CFrame.new(s * A.bodySize.X / 2, 0.12, -0.29) * R(0, 0, -s * 16),
				Vector3.new(0.32, 0.34, 0.26),
				"neon"
			)
		end)
		local top, _, k = topOf(ctx, A)
		local stemH = 0.36 * k
		box(
			ctx,
			"MushroomStem",
			hex("#EDE1C8"),
			top * CFrame.new(0, stemH / 2 - 0.08 * k, 0),
			Vector3.new(0.38 * k, stemH, 0.38 * k)
		)
		-- r2 (review: a two-slab cap read as a lamp or a hat): three steps, each narrower, the rim
		-- the thinnest, so the edge steps up into a dome
		local rimSize = Vector3.new(1.93, 0.16, 1.57) * k
		local rim = top * CFrame.new(0, stemH - 0.12 * k + rimSize.Y / 2, 0)
		box(ctx, "GlowCap", "a", rim, rimSize, "neon")
		local midSize = Vector3.new(1.55, 0.24, 1.22) * k
		local mid = rim * CFrame.new(0, rimSize.Y / 2 + midSize.Y / 2 - 0.04 * k, 0)
		box(ctx, "GlowCapMid", "a", mid, midSize, "neon")
		local crownSize = Vector3.new(1.05, 0.2, 0.82) * k
		local crown = mid * CFrame.new(0, midSize.Y / 2 + crownSize.Y / 2 - 0.03 * k, 0)
		box(ctx, "GlowCapTop", "a", crown, crownSize, "neon")
		local spot = hex("#F4FFF8")
		-- spots on the crown's top (one at the front, a pair at the back), one on each side of the
		-- cap's body and one at its back; never a pair on the front, which read as a second face
		-- (round 2)
		local h = crownSize / 2
		Kit.sides({ Vector3.new(0, h.Y, -0.4 * h.Z), Vector3.new(0.5 * h.X, h.Y, 0.45 * h.Z) }, function(d: Vector3)
			Kit.patch(ctx, "CapSpot", spot, crown, crownSize, d, 0.15 * k, nil, nil, 0)
		end)
		local m = midSize / 2
		Kit.sides({ Vector3.new(m.X, 0, 0.25 * m.Z), Vector3.new(0, 0, m.Z) }, function(d: Vector3)
			Kit.patch(ctx, "CapSpot", spot, mid, midSize, d, 0.16 * k, nil, nil, 0)
		end)
	end,
}

-- Crowned Slime (Grotto, Mythic): a gold crown on its dome and a gold trim round the lower edge of
-- its widest tier. The ruby sits below the central diamond, with teal gems under the
-- outer spires and on the sides. The rear repeats the three high points.
handlers.slime_crown = {
	post = function(ctx: Ctx, A: Anatomy)
		-- A royal mantle spreads from the shoulders. Each fold has a gold clasp.
		pair(function(s: number)
			local root = A.body * CFrame.new(s * (A.bodySize.X / 2 - 0.09), 0.38, 0.03)
			local fold = root * R(0, 0, s * 25) * CFrame.new(0, -0.34, 0)
			box(ctx, "Mantle", "s", fold, Vector3.new(0.55, 1.43, 1.96))
			box(ctx, "Clasp", "a", root * CFrame.new(0, 0, -1.04) * R(0, 0, 45), Vector3.new(0.29, 0.29, 0.19))
		end)
		local top, _, k = topOf(ctx, A)
		-- r2 (review: overlapping corner pyramids and a stray pearl on top read as messy close up)
		local rx, rz, t, hb = 0.6 * k, 0.46 * k, 0.13 * k, 0.2 * k
		local band = top * CFrame.new(0, hb / 2 - 0.05 * k, 0)
		local zf = rz - t / 2
		box(ctx, "CrownBand", "a", band * CFrame.new(0, 0, -zf), Vector3.new(2 * rx, hb, t))
		box(ctx, "CrownBand", "a", band * CFrame.new(0, 0, zf), Vector3.new(2 * rx, hb, t))
		-- the sides run between the front and back bars, so no two top faces overlap
		pair(function(s: number)
			box(ctx, "CrownSide", "a", band * CFrame.new(s * (rx - t / 2), 0, 0), Vector3.new(t, hb, 2 * (rz - t)))
		end)
		-- Open up the valleys so the raised corners survive the downward card angle.
		-- All eight points seat inside the band and grow with it at the last evolution.
		local u = rx / 2.5
		local rim = band * CFrame.new(0, hb / 2, 0)
		for _, z in { -zf, zf } do
			box(
				ctx,
				"CrownPoint",
				"a",
				rim * CFrame.new(0, 0.115 * k, z) * R(0, 0, 45),
				Vector3.new(0.29, 0.29, 0.08) * k
			)
			if z < 0 then
				pair(function(s: number)
					box(
						ctx,
						"CrownPoint",
						"a",
						rim * CFrame.new(s * 0.27 * k, 0, z) * R(0, 0, 45),
						Vector3.new(0.115, 0.115, 0.08) * k
					)
				end)
			end
			pair(function(s: number)
				local post = rim * CFrame.new(s * 2 * u, 0, z) * R(0, 0, -s * 18)
				box(ctx, "CrownPoint", "a", post * CFrame.new(0, 0.125 * k, 0), Vector3.new(0.16, 0.35, 0.085) * k)
			end)
		end
		-- the gems: the ruby under the middle point, teal under the corner points and on the sides
		box(
			ctx,
			"CrownGem",
			hex("#E0405A"),
			band * CFrame.new(0, 0, -rz) * R(0, 0, 45),
			Vector3.new(0.13 * k, 0.13 * k, 0.07 * k),
			"neon"
		)
		pair(function(s: number)
			box(
				ctx,
				"CrownGem",
				hex("#3FD0C0"),
				band * CFrame.new(s * 2 * u, 0, -rz) * R(0, 0, 45),
				Vector3.new(0.1 * k, 0.1 * k, 0.06 * k),
				"neon"
			)
		end)
		pair(function(s: number)
			box(
				ctx,
				"CrownGem",
				hex("#3FD0C0"),
				band * CFrame.new(s * rx, 0, 0) * R(45, 0, 0),
				Vector3.new(0.06 * k, 0.1 * k, 0.1 * k),
				"neon"
			)
		end)
		-- the Mythic trim (r2 review: the body read as a Common's): a gold band round the lower edge
		-- of the body's widest tier, half sunk into it and hanging a little below it, under the smile
		-- (r2 round 2: a trim in the base step under that tier was hidden in the card view)
		local B = A.bodySize
		local c = Kit.stepOf(B, 0.16)
		local tt, th = 0.1, 0.14
		local edge = A.body * CFrame.new(0, -B.Y / 2 + c - 0.04 + th / 2, 0)
		local ix, iz = B.X / 2, B.Z / 2 - tt / 2
		box(ctx, "GoldTrim", "a", edge * CFrame.new(0, 0, -B.Z / 2), Vector3.new(B.X + tt, th, tt))
		box(ctx, "GoldTrim", "a", edge * CFrame.new(0, 0, B.Z / 2), Vector3.new(B.X + tt, th, tt))
		pair(function(s: number)
			box(ctx, "GoldTrimSide", "a", edge * CFrame.new(s * ix, 0, 0), Vector3.new(tt, th, 2 * iz))
		end)
	end,
}

-- Frost Slime (Polar, slides): a heap of fresh snow on its dome (three soft steps, each narrower,
-- the lowest no wider than the dome) and a cluster of ice shards each side (prisms turned square to
-- their axis, the tall one with a narrower tip) leaning out of the snow.
handlers.slime_snow_cap = {
	-- the Frost Slime keeps its plan's eye size (Codex blind eye review 2026-12-10: the clearer
	-- expression)
	pre = function(ctx: Ctx)
		ctx.flags.eyeOwnSize = true
	end,
	post = function(ctx: Ctx, A: Anatomy)
		-- Long low runners curl up at the nose like the tips of a sled.
		local B = A.bodySize
		pair(function(s: number)
			local foot = A.body * CFrame.new(s * B.X * 0.37, -B.Y / 2 + 0.06, 0)
			box(ctx, "IceRunner", "s", foot, Vector3.new(0.38, 0.28, B.Z * 1.04))
			box(
				ctx,
				"RunnerTip",
				"a",
				foot * CFrame.new(0, 0.13, -B.Z * 0.53) * R(34, 0, 0),
				Vector3.new(0.42, 0.2, 0.49)
			)
			Kit.wedge(
				ctx,
				"IceFin",
				"a",
				A.body * CFrame.new(s * B.X * 0.5, 0.11, 0.5) * R(0, 0, -s * 27),
				Vector3.new(0.34, 1.04, 1.35)
			)
		end)
		local top, S, k = topOf(ctx, A)
		-- stepped cushions, so the snow reads soft rather than as a flat lid (judge round 1); r2
		-- (review: a cap overhanging the dome read as a cake plate): the lowest step lies on the dome's
		-- top, inside its outline, and the heap rises higher in the middle
		local capSize = Vector3.new(S.X * 0.86, 0.22 * k, S.Z * 0.84)
		local cap = top * CFrame.new(0, capSize.Y / 2 - 0.08 * k, 0)
		Kit.mass(ctx, "SnowCap", "a", cap, capSize, nil, 0.25)
		local moundSize = Vector3.new(S.X * 0.64, 0.22 * k, S.Z * 0.62)
		local mound = cap * CFrame.new(0, capSize.Y / 2 + moundSize.Y / 2 - 0.05 * k, 0.03 * k)
		Kit.mass(ctx, "SnowMound", "a", mound, moundSize, nil, 0.25)
		local peakSize = Vector3.new(S.X * 0.34, 0.14 * k, S.Z * 0.32)
		box(
			ctx,
			"SnowPeak",
			"a",
			mound * CFrame.new(0, moundSize.Y / 2 + peakSize.Y / 2 - 0.04 * k, 0.02 * k),
			peakSize
		)
		-- a cluster of two ice shards a side, a tall one and a short one leaning further out (judge
		-- round 1: one tall shard a side read as a pair of ears)
		local iceHi, iceLo = hex("#A6E0FF"), hex("#7CC8F5")
		local base = cap * CFrame.new(0, capSize.Y / 2, 0)
		pair(function(s: number)
			local foot = base * CFrame.new(s * 0.36 * k, -0.08 * k, 0.2 * k) * R(10, 0, -s * 16)
			box(
				ctx,
				"IceShard",
				iceHi,
				foot * CFrame.new(0, 0.24 * k, 0) * R(0, 45, 0),
				Vector3.new(0.22, 0.48, 0.22) * k,
				"shiny"
			)
			box(
				ctx,
				"IceShardTip",
				iceHi,
				foot * CFrame.new(0, 0.55 * k, 0) * R(0, 45, 0),
				Vector3.new(0.12, 0.22, 0.12) * k,
				"shiny"
			)
			local low = base * CFrame.new(s * 0.58 * k, -0.08 * k, 0.02 * k) * R(4, 0, -s * 44)
			box(
				ctx,
				"IceShardSmall",
				iceLo,
				low * CFrame.new(0, 0.15 * k, 0) * R(0, 45, 0),
				Vector3.new(0.17, 0.3, 0.17) * k,
				"shiny"
			)
		end)
	end,
}

-- Gilded Slime (Radiant Scar, infected): three Hallow crystals (PetParts/Hallow, the pieces batch
-- C's turned woodland grows) out of its dome: a tall pale-gold blade in the middle tapering from a
-- wide root, its triangle facing forwards, and a shorter glowing thorn each side leaning out, set a
-- little behind it; glowing gold flecks on its flanks and back; its heart glows gold (recipe
-- `core = "glow"`). BST-03 round 4: square prisms with a wedge cap read as mushrooms.
handlers.slime_gilded = {
	post = function(ctx: Ctx, A: Anatomy)
		-- Diamond facets bulge at the waist and return to a narrow foot.
		pair(function(s: number)
			local edge = A.body * CFrame.new(s * (A.bodySize.X / 2 - 0.06), 0, 0)
			box(ctx, "JewelFacet", "b", edge * R(0, 0, 45), Vector3.new(0.97, 0.97, 1.19), "glass")
			box(
				ctx,
				"JewelInlay",
				"a",
				edge * CFrame.new(s * 0.29, 0, -0.61) * R(0, 0, 45),
				Vector3.new(0.34, 0.34, 0.12),
				"neon"
			)
		end)
		local top, _, k = topOf(ctx, A)
		local up = top.UpVector
		local back = -top.LookVector
		-- a crystal cluster, not a row: a tall blade leaning back a little, a pair of middle shards
		-- set behind it leaning out and back, and a pair of small glowing chips low in front leaning
		-- well out (BST-03 round 4 review: three spikes in a fan read as a crown or a unicorn horn)
		Hallow.blade(
			ctx,
			"Crystal",
			Hallow.frame((top * CFrame.new(0, -0.08 * k, 0)).Position, (up + back * 0.22).Unit, top.RightVector),
			0.8 * k,
			0.44 * k,
			{ paint = Hallow.C.crystal, depth = 0.26 * k, sink = 0.12 * k }
		)
		pair(function(s: number)
			local side = top.RightVector * s
			Hallow.shard(
				ctx,
				"CrystalShard",
				Hallow.frame(
					(top * CFrame.new(s * 0.26 * k, -0.06 * k, 0.2 * k)).Position,
					(up + side * 0.55 + back * 0.35).Unit,
					side
				),
				0.48 * k,
				0.3 * k,
				{ paint = Hallow.C.vein, depth = 0.2 * k, sink = 0.1 * k }
			)
			Hallow.shard(
				ctx,
				"CrystalChip",
				Hallow.frame(
					(top * CFrame.new(s * 0.36 * k, -0.06 * k, -0.16 * k)).Position,
					(up + side * 1.1 - back * 0.2).Unit,
					side
				),
				0.3 * k,
				0.24 * k,
				{ glow = true, paint = Hallow.C.glow, depth = 0.18 * k, sink = 0.08 * k }
			)
		end)
		-- glowing gold flecks floating inside the jelly ("Gold flecks shimmer inside it"), seen
		-- through the glass, clear of the heart and a step in from the shell (thin vein bars on the
		-- flanks read as sticks leaning on it, round 2; flecks on the surface as tabs on its edges,
		-- BST-03 round 4)
		local B = A.bodySize
		-- pale glowing flecks: r2 warmed the shell to gold, where gold flecks would vanish
		local fleck = hex("#FFF2C2")
		local spotsAt = {
			Vector3.new(0.36 * B.X, 0.06 * B.Y, -0.2 * B.Z),
			Vector3.new(0, 0.28 * B.Y, 0.36 * B.Z),
		}
		Kit.sides(spotsAt, function(d: Vector3)
			Hallow.leaf(ctx, "GoldFleck", A.body * CFrame.new(d), 0.19 * k, fleck, "neon")
		end)
	end,
}

return handlers
