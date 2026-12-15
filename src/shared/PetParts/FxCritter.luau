--!strict
-- Fx of rev 148 batch E (BST-06, the critters: Honey Queen, Glowball Scarab, Glowlure Angler, Drift
-- Pika, Orrery Beetle, Lantern Watchcat; docs/notes/BESTIARY-148.md §2-§3). One handler per fx id, as
-- in PetParts/Fx (stages pre, shape, post); PetParts/Fx loads this table and refuses an id it already
-- has, so every id here starts with its species' short name (queen_, scarab_, angler_, pika_,
-- orrery_, watchcat_).
--
-- Each species keeps one identity piece big enough to change its outline at phone size (a crown and
-- glass wings, a glowing block, a lantern lure, a grass tuft, planets on brass rings, a stone
-- lantern). Every piece is mirrored (Kit.pair, Kit.sides) or on the centre line, and sunk into what it
-- stands on; species colours that are not in the recipe palette are fixed here.

local Kit = require(script.Parent.Kit)

type Ctx = Kit.Ctx
type Anatomy = Kit.Anatomy
type Paint = Kit.Paint

local V, R = Kit.V, Kit.R
local box, seg, pair = Kit.box, Kit.seg, Kit.pair
local hex = Color3.fromHex

local handlers: { [string]: Kit.FxHandler } = {}

-- head-size factor (as PetParts/Fx)
local function hk(A: Anatomy): number
	return math.min(A.headSize.X, A.headSize.Y) / 1.2
end

-- Honey Queen (Birch, Epic): a tiny crown between two short antennae. The crown is a gold band round
-- a royal-purple velvet cap, three gold points along its front (the middle one tallest) and a glowing
-- amber gem under the middle point; the purple shows between the points, so the gold crown reads on
-- the gold head. The antennae are short dark bars leaning out from beside the crown, a knob on each.
handlers.queen_crown = {
	post = function(ctx: Ctx, A: Anatomy)
		local S = A.headSize
		-- the crown 1.3 times the head factor (round 1 review: a purple speck at phone size)
		local k = hk(A) * 1.3
		local top = A.head * CFrame.new(0, S.Y / 2, 0)
		local gold, velvet = hex("#F2C440"), hex("#7A3AA0")
		local band = Vector3.new(0.78, 0.2, 0.54) * k
		box(ctx, "CrownBand", gold, top * CFrame.new(0, band.Y / 2 - 0.03 * k, 0), band)
		box(ctx, "CrownCap", velvet, top * CFrame.new(0, 0.14 * k, 0), Vector3.new(0.6, 0.33, 0.36) * k)
		-- points: squares turned 45 degrees about the forward axis, their lower half inside the band,
		-- standing between its front face and the cap's (0.045 k clear of both, so no face lies flush;
		-- the gem sits on the band's face below the middle point); the three never overlap
		local function point(x: number, side: number)
			local at = top * CFrame.new(x * k, band.Y - 0.03 * k, -0.18 * k) * R(0, 0, 45)
			box(ctx, "CrownPoint", gold, at, Vector3.new(side, side, 0.09) * k)
		end
		point(0, 0.22)
		pair(function(s: number)
			point(s * 0.29, 0.17)
		end)
		box(
			ctx,
			"CrownGem",
			hex("#FF9A1A"),
			top * CFrame.new(0, band.Y * 0.42, -band.Z / 2 - 0.02 * k),
			Vector3.new(0.16, 0.13, 0.08) * k,
			"neon"
		)
		-- the antennae at the head's own scale, rooted just outside the wider band
		local ka = hk(A)
		pair(function(s: number)
			local base = A.head * Vector3.new(s * (band.X / 2 + 0.1 * ka), S.Y / 2 - 0.06, -0.12 * ka)
			local tip = base + V(s * 0.2, 0.5, 0.14) * ka
			seg(ctx, "Antenna", "a", base, tip, 0.1 * ka)
			box(ctx, "AntennaTip", "a", CFrame.new(tip) * A.head.Rotation, Vector3.new(0.22, 0.22, 0.22) * ka)
		end)
	end,
}

-- Glowball Scarab (Amber, Rare): the glowing amber block it pushes, a stepped neon cube on the
-- ground in front of its face (the plan's `ball` sets where; the forelegs push on its back face). A
-- deep amber, so the neon still reads amber, not lemon; no shine square (round 1 review: a white
-- square on its front read as a tooth).
handlers.scarab_glowball = {
	post = function(ctx: Ctx, _A: Anatomy)
		local at, side = ctx.flags.ballAt, tonumber(ctx.flags.ballSize)
		if typeof(at) ~= "CFrame" or not side then
			return
		end
		Kit.mass(ctx, "Glowball", hex("#FF9A20"), at, Vector3.one * side, "neon")
	end,
}

-- Glowball Scarab: a short gold horn curving up from the top of its face (on the centre line, between
-- and above the eyes), a gold seam down the middle of its green shell and two gold specks on each
-- case (round 1 review: one long glass shine a case read as a pause sign from above).
handlers.scarab_horn = {
	post = function(ctx: Ctx, A: Anatomy)
		local k = hk(A)
		local H, S = A.head, A.headSize
		local base = H * Vector3.new(0, S.Y * 0.28, -S.Z / 2 + 0.06)
		local up, look = H.UpVector, H.LookVector
		local pts = { base, base + (up * 0.3 + look * 0.22) * k, base + (up * 0.62 + look * 0.16) * k }
		Kit.chain(ctx, "Horn", "s", pts, 0.3 * k, 0.2 * k)
		local B = A.bodySize
		Kit.patch(ctx, "ShellSeam", "s", A.body, B, Vector3.yAxis, 0.11, B.Z * 0.92)
		Kit.sides({ V(-0.5, 1, 0.35), V(-0.62, 0.9, -0.4) }, function(d: Vector3)
			local spot = Kit.onSurf(A.body, B, d, 0.01) * R(0, 45, 0)
			box(ctx, "ShellSpeck", "s", spot, Vector3.new(0.18, 0.08, 0.18))
		end)
	end,
}

-- Glowlure Angler (Coral, Uncommon): bigger, friendly eyes and a bent stalk rising from the top of
-- its head, arching forwards and down, holding a warm glowing square lure in front of and above its
-- face (on the centre line, clear of the eyes' line of sight). The stalk is the fish's only dorsal
-- spine (the plan's spiky dorsal fin is off: round 1 review, it read as a crest or cat ears); the lure
-- is a big warm neon cube hanging wholly above the body's top and out in front of the face, so the
-- silhouette shows it at phone size (round 1 review: a small pale lure was lost there).
handlers.angler_lure = {
	pre = function(ctx: Ctx)
		ctx.flags.dorsal = true
	end,
	shape = function(_ctx: Ctx, A: Anatomy)
		A.eyeScale = math.max(A.eyeScale, 1.55)
	end,
	post = function(ctx: Ctx, A: Anatomy)
		local B = A.bodySize
		local h, L = B.Y / 2, B.Z
		local function at(y: number, f: number): Vector3
			return A.body * Vector3.new(0, y, -f)
		end
		local pts = { at(h - 0.1, 0.2 * L), at(h + 0.9, 0.3 * L), at(h + 1.35, 0.62 * L), at(h + 1.19, 0.95 * L) }
		Kit.chain(ctx, "LureStalk", "a", pts, 0.15, 0.11)
		local lure = CFrame.new(pts[4] - Vector3.new(0, 0.36, 0)) * A.body.Rotation
		Kit.mass(ctx, "Lure", hex("#FFC23A"), lure, Vector3.new(0.62, 0.62, 0.62), "neon")
	end,
}

-- Drift Pika (Polar, Uncommon): small round grey-blue ears set wide on the head: each one flat block,
-- a little wider than tall, with a pink inner patch on its front, leaning out on one axis only (review
-- round 2: a stepped ear turned on two axes read as tumbled ice cubes).
handlers.pika_ears = {
	post = function(ctx: Ctx, A: Anatomy)
		local H, S = A.head, A.headSize
		local e = math.min(S.X, S.Y) / 1.2
		local c = Kit.stepOf(S)
		local d = 0.44 * e
		local ear = hex("#B8C6D6")
		pair(function(s: number)
			local root = H * Vector3.new(s * (S.X / 2 - c - d * 0.3), S.Y / 2, 0.02 * S.Z)
			local frame = CFrame.new(root) * H.Rotation * R(0, 0, -s * 15)
			local th = 0.22 * e
			box(ctx, "Ear", ear, frame * CFrame.new(0, d * 0.3, 0), Vector3.new(d, d * 0.88, th))
			box(ctx, "EarInner", "s", frame * CFrame.new(0, d * 0.34, -th / 2), Vector3.new(d * 0.52, d * 0.46, 0.08))
		end)
	end,
}

-- Drift Pika: a little posy of dry grass held in its mouth under the nose: a straw tie on the mouth
-- and, on each side, three short blades fanning out from it (one rising, one level, one dipping a
-- little; straw, pale straw, a dry green), a lilac flower on the rising blade and a seed head on the
-- level one, the whole posy about as wide as the head. Round 1 review: one long straight bunch with
-- drooping ends read as a moustache or a stick; thin bars fanning out from the nose read as whiskers
-- (dev render 2) and blades drooping from the mouth as tentacles (dev render 3).
handlers.pika_grass = {
	post = function(ctx: Ctx, A: Anatomy)
		local H = A.head
		local k = hk(A)
		local up, look, right = H.UpVector, H.LookVector, H.RightVector
		local m = A.nose - up * 0.26 * k + look * 0.05 * k
		local straw, pale, green = hex("#C9B46A"), hex("#E6D59A"), hex("#A8B466")
		box(ctx, "GrassTie", straw, CFrame.new(m) * H.Rotation, Vector3.new(0.34, 0.28, 0.28) * k)
		-- each blade from inside the tie out, rolled up by `roll` degrees, at its own depth (front
		-- faces apart); never wider than the head (the size class measures the widest side)
		local blades = {
			{ roll = 24, len = 0.42, back = 0.0, paint = green },
			{ roll = 4, len = 0.5, back = 0.06, paint = straw },
			{ roll = -14, len = 0.36, back = -0.06, paint = pale },
		}
		pair(function(s: number)
			for i, b in blades do
				local dir = (right * s * math.cos(math.rad(b.roll)) + up * math.sin(math.rad(b.roll)))
				local from = m + (right * s * 0.08 - look * b.back) * k
				local mid = from + dir * (b.len / 2) * k
				local frame = CFrame.new(mid) * H.Rotation * R(0, 0, s * b.roll)
				box(ctx, "Grass", b.paint, frame, Vector3.new(b.len, 0.12, 0.09) * k)
				local tip = from + dir * (b.len - 0.04) * k
				if i == 1 then
					-- a lilac flower: a small square bloom on the blade's tip
					box(
						ctx,
						"GrassFlower",
						hex("#C9A3E8"),
						CFrame.new(tip) * H.Rotation * R(0, 0, 45),
						Vector3.new(0.2, 0.2, 0.14) * k
					)
				elseif i == 2 then
					-- a seed head carrying on the blade's line
					box(
						ctx,
						"GrassSeed",
						pale,
						CFrame.new(tip + dir * 0.08 * k) * H.Rotation * R(0, 0, s * b.roll),
						Vector3.new(0.26, 0.17, 0.15) * k
					)
				end
			end
		end)
	end,
}

-- Lantern Watchcat: a cat's face without a muzzle (a small dark stone nose and a smile under it) and
-- gold-leaf ear tips: on each pointed ear (recipe ears "pointy", Features' wedge ear) a smaller wedge
-- of the same shape covering its top 40 %, a little thicker than the ear so it stands proud of both
-- faces (the shared ear_tips cubes sat on the tips as two gold blocks, dev render 4)
handlers.watchcat_face = {
	pre = function(ctx: Ctx)
		-- a small smile set low, clear of the eyes (round 1 review: a wider one joined the eyes into a
		-- mask)
		ctx.flags.mouth = 0.28
		ctx.flags.mouthY = -0.6
	end,
	post = function(ctx: Ctx, A: Anatomy)
		local k = hk(A)
		local H, S = A.head, A.headSize
		-- the pointy ear's frame, as Features.ears builds it (h, w, t, tilt of "pointy")
		local e = math.min(S.X, S.Y) / 1.2
		local h, w, t, f = 0.8 * e, 0.6 * e, 0.2 * e, 0.4
		local c = Kit.stepOf(S)
		pair(function(s: number)
			local x = math.max(S.X / 2 - c - w * 0.3, w * 0.62)
			local root = H * Vector3.new(s * x, S.Y / 2, 0.05 * S.Z)
			local frame = CFrame.new(root) * H.Rotation * R(-6, -s * 8, -s * 12) * CFrame.new(0, h / 2 - h * 0.14, 0)
			local turn = R(0, if s < 0 then 90 else -90, 0)
			-- moved out past the ear's back face (0.035 e) and further up, so its slope also stands
			-- proud of the ear's (the slope's normal is (0, w, -h): rising h / w per stud back)
			local at = frame * turn * CFrame.new(0, h * (1 - f) / 2 + 0.085 * e, w * (1 - f) / 2 + 0.035 * e)
			Kit.wedge(ctx, "EarTip", "a", at, Vector3.new(t * 1.45, h * f, w * f))
		end)
		box(
			ctx,
			"Nose",
			hex("#8C8270"),
			CFrame.new(A.nose + H.UpVector * 0.1 * k + H.LookVector * 0.03 * k) * H.Rotation,
			Vector3.new(0.26, 0.17, 0.12) * k
		)
	end,
}

-- Orrery Beetle (Polar, Rare): a little brass orrery on its shell. A level, flat square ring of four
-- thin, wide brass plates lies just over the shell, out past its sides and back and ending at its
-- front (the front and back plates the full width, the side plates between them end to end, so
-- nothing overlaps at the corners), held by two small feet; an orange sun cube rides high over the middle on a brass stand; a blue planet sits low
-- on the ring's front, to the left, and a white one high at the back, to the right, on an arm from
-- the stand, so the three spread apart from every side; pale star specks on the shell. The planets
-- and the arm are one-sided on purpose (`orbit`). Review rounds 1 to 5: rings arching over the back
-- stood edge on as posts (a tripod, a crane claw), two tilted rings crossed as a stick cage, a ring
-- of thin bars (then of plates overlapping at the corners) round the sun read as bent arms gripping
-- it, and planets on the centre line stacked under the sun as a totem or hid behind it; round 6: a
-- ring parallel to the nose-down shell read as a seesaw from the side.
handlers.orrery_rings = {
	post = function(ctx: Ctx, A: Anatomy)
		local B = A.bodySize
		local brass = hex("#C9A04A")
		-- the ring's least gap over the shell's top, its plates' thickness and width, and the half
		-- extents of its outer edge: out past the shell's sides and back, its front edge at the shell's
		-- front (review round 6: a front edge out over the head)
		local gap, pt, pw = 0.08, 0.15, 0.46
		local hx = B.X / 2 + 0.16
		local zf, zb = B.Z / 2 - 0.02, B.Z / 2 + 0.16
		local hz = (zf + zb) / 2
		-- the shell's top at a point of its own top face (x, z: across and backwards)
		local function shellTop(x: number, z: number): number
			return (A.body * Vector3.new(x, B.Y / 2, z)).Y
		end
		-- level in the pet's frame (review round 6: a ring parallel to the shell, which pitches a little
		-- nose-down, read as a seesaw from the side), clear of the shell's highest corner
		local high = -math.huge
		for _, c in { V(-1, 0, -1), V(1, 0, -1), V(-1, 0, 1), V(1, 0, 1) } do
			high = math.max(high, shellTop(c.X * B.X / 2, c.Z * B.Z / 2))
		end
		local mid = A.body * Vector3.new(0, B.Y / 2, (zb - zf) / 2)
		local ring = CFrame.new(mid.X, high + gap + pt / 2, mid.Z)
		local ringBottom = high + gap
		for _, f in { 1, -1 } do
			box(ctx, "Ring", brass, ring * CFrame.new(0, 0, -f * (hz - pw / 2)), Vector3.new(2 * hx, pt, pw))
		end
		pair(function(s: number)
			local x = s * (hx - pw / 2)
			box(ctx, "Ring", brass, ring * CFrame.new(x, 0, 0), Vector3.new(pw, pt, 2 * hz - 2 * pw))
			-- a short foot from the side plate's inner half down into the shell's top near its back,
			-- where the gap is least (round 7: feet at the middle showed as table legs)
			local at = ring * Vector3.new(s * (hx - pw + 0.08), 0, 0)
			at = Vector3.new(at.X, at.Y, (A.body * Vector3.new(0, 0, B.Z * 0.36)).Z)
			local foot = A.body:PointToObjectSpace(at)
			local low = shellTop(foot.X, foot.Z) - 0.06
			local fh = ringBottom + 0.04 - low
			box(ctx, "OrreryFoot", brass, CFrame.new(at.X, low + fh / 2, at.Z), Vector3.new(0.16, fh, 0.16))
		end)
		-- the sun on its stand, well above the ring
		local su, sd = 1.0, 0.58
		local standLow = shellTop(0, (zb - zf) / 2) - 0.08 - ring.Position.Y
		local sh = su - standLow
		box(ctx, "OrreryStand", brass, ring * CFrame.new(0, standLow + sh / 2, 0), Vector3.new(0.16, sh, 0.16))
		box(ctx, "Sun", hex("#F59A3A"), ring * CFrame.new(0, su, 0), Vector3.new(sd, sd, sd))
		-- the blue planet low on the ring's front, to the left; the white one high at the back, to the
		-- right, on an arm from the stand
		local blue = 0.5
		local p1 = box(
			ctx,
			"Planet",
			hex("#5AA0E8"),
			ring * CFrame.new(-0.52, pt / 2 + blue / 2 - 0.02, -(hz - pw / 2)),
			Vector3.new(blue, blue, blue)
		)
		local white = 0.46
		local armY = su - 0.34
		local tipAt = ring * Vector3.new(0.62, armY, 0.62)
		local arm = seg(ctx, "OrreryArm", brass, ring * Vector3.new(0, armY, 0), tipAt, 0.1)
		local p2 =
			box(ctx, "Planet", hex("#F2F7FF"), CFrame.new(tipAt) * ring.Rotation, Vector3.new(white, white, white))
		Kit.oneSided("orbit", { p1, p2, arm })
		-- star specks in the ring's opening and on the shell's flanks
		Kit.sides({ V(-0.24, 1, 0.32), V(-0.24, 1, -0.32) }, function(d: Vector3)
			local at = A.body * CFrame.new(d.X, B.Y / 2 + 0.01, d.Z) * R(0, 45, 0)
			box(ctx, "StarSpeck", "s", at, Vector3.new(0.15, 0.08, 0.15), "neon")
		end)
		pair(function(s: number)
			local at = A.body * CFrame.new(s * (B.X / 2 + 0.01), 0, 0.1) * R(45, 0, 0)
			box(ctx, "StarSpeck", "s", at, Vector3.new(0.08, 0.15, 0.15), "neon")
		end)
	end,
}

-- Lantern Watchcat (Radiant Scar, Rare): a stone lantern carried on its back like a pack: a broad
-- stone back board lying flat against its back from the waist up past the shoulders, a shelf at the
-- board's top reaching back, and on it the lantern (the wide glowing fire box, a roof of an eave and a
-- gable, a gold finial), the top of the light and the roof over the head's top so they show from the
-- front. Round 1 review: a thin post rising up the back read as a street lamp, and a lantern close
-- behind the head as something stuck on it. The deep umber frame keeps the light distinct from the gold ear tips.
handlers.watchcat_lantern = {
	post = function(ctx: Ctx, A: Anatomy)
		local B = A.bodySize
		local headTop = (A.head * Vector3.new(0, A.headSize.Y / 2, 0)).Y
		local headBack = (A.head * Vector3.new(0, 0, A.headSize.Z / 2)).Z
		local stone = hex("#746654")
		-- the board's front face just behind the head's back, sunk into the body's back below it
		local front = math.max(headBack + 0.03, B.Z / 2 - 0.05)
		local light = headTop + 0.91 -- the fire box's middle
		local shelf = light - 0.32
		local low = B.Y * 0.42
		box(
			ctx,
			"LanternBoard",
			stone,
			CFrame.new(0, (low + shelf) / 2, front + 0.12),
			Vector3.new(0.86, shelf - low, 0.24)
		)
		-- a chunky pack on the board's lower half, so from the side it reads as carried, not as a post
		box(ctx, "LanternPack", stone, CFrame.new(0, B.Y * 0.66, front + 0.42), Vector3.new(0.78, 0.96, 0.46))
		local z = front + 0.69
		local function at(y: number): CFrame
			return CFrame.new(0, y, z)
		end
		-- (its front face 0.02 behind the board's, never flush with it)
		box(ctx, "LanternLedge", stone, at(shelf) * CFrame.new(0, 0, 0.02), Vector3.new(0.8, 0.1, 1.38))
		box(ctx, "LanternLight", hex("#FFAA2B"), at(light), Vector3.new(0.64, 0.56, 0.64), "neon")
		-- the roof: a wide eave and a gable on it (two wedges, the ridge running front to back), so it
		-- reads as a little roof from the front and the card view (a flat slab read as a hat brim)
		box(ctx, "LanternRoof", stone, at(light + 0.335), Vector3.new(0.96, 0.13, 0.96))
		pair(function(s: number)
			local half = CFrame.new(s * 0.21, light + 0.54, z) * R(0, -s * 90, 0)
			Kit.wedge(ctx, "LanternGable", stone, half, Vector3.new(0.82, 0.3, 0.42))
		end)
		box(ctx, "LanternFinial", "a", at(light + 0.74), Vector3.new(0.16, 0.16, 0.16))
	end,
}

return handlers
