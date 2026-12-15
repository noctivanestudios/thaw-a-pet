--!strict
-- Five-star anatomy, built in recipe space before the final fit and recolour.
-- The sockets are on the finished animal, so a patch of fur, a sail or a
-- branch moves with its own host even on the short and long body plans.
local Kit = require(script.Parent.Kit)
type Ctx = Kit.Ctx
type Form = (Ctx) -> ()
local V, T, R = Vector3.new, CFrame.new, Kit.R
local pair, box, tri = Kit.pair, Kit.box, Kit.wingTri

local function part(c: Ctx, name: string): BasePart
	return assert(c.model:FindFirstChild(name), name) :: BasePart
end

-- Positions in fractions of the host's dimensions. The front is -Z.
local function at(p: BasePart, x: number, y: number, z: number): CFrame
	return p.CFrame * T(p.Size * V(x, y, z))
end

-- The wide heel sinks into the host. The long outside edge comes to a
-- point. Mirroring the frame alone would reverse one of the two slopes.
local function blade(c: Ctx, name: string, paint: string, base: CFrame, s: number, w: number, h: number, thick: number)
	return tri(c, name, paint, base, s * w * 0.52, -h * 0.12, -s * w, h, thick, nil)
end

-- Double fork above a crown or shell, with a coloured bud at the elbow.
local function fork(host: string, width: number, height: number, spread: number, tine: number, z: number): Form
	return function(c)
		local p = part(c, host)
		pair(function(s)
			local base = at(p, s * width, 0.4, z) * R(8, 0, -s * spread)
			local d = height * 0.167
			box(c, "Bough", "a", base * T(0, height * 0.37, 0), V(d, height * 0.89, d * 1.32), nil)
			local elbow = base * T(0, height * 0.67, 0) * R(-8, 0, s * 34)
			box(c, "BoughTip", "s", elbow * T(0, height * 0.25, 0), V(d * 0.87, height * 0.61, d * 1.21), nil)
			local branch = base * T(0, height * 0.41, 0) * R(15, 0, -s * 49)
			box(c, "Fork", "a", branch * T(0, height * tine * 0.44, 0), V(d * 0.89, height * tine, d * 1.02), nil)
			box(
				c,
				"Bud",
				"s",
				branch * T(0, height * tine * 0.94, 0) * R(0, 0, s * 22),
				V(d * 1.36, d * 1.45, d * 1.44),
				"shiny"
			)
		end)
	end
end

-- Fan of layered pinions, sitting on either the jaw, the shoulder or
-- the outer edge of a shell. A swept rear row leaves the face open.
local function fan(
	host: string,
	name: string,
	rays: number,
	angle: number,
	step: number,
	len: number,
	y: number,
	z: number
): Form
	return function(c)
		local p = part(c, host)
		pair(function(s)
			for i = 1, rays do
				local t = (i - 1) / math.max(1, rays - 1)
				local root = at(p, s * 0.427, y - 0.22 * t, z + 0.16 * t)
					* R(14 + t * 16, s * (9 + t * 13), -s * (angle + step * (i - 1)))
				local h = len * (1 - 0.17 * t)
				blade(c, name, if i % 2 == 1 then "a" else "s", root, s, h * (0.39 + 0.11 * t), h, h * 0.28)
			end
		end)
	end
end

local function crown(host: string, name: string, count: number, length: number, flare: number, z: number): Form
	return function(c)
		local p = part(c, host)
		pair(function(s)
			for i = 1, count do
				local t = (i - 1) / math.max(1, count - 1)
				local base = at(p, s * (0.145 + t * 0.25), 0.415, z + t * 0.09)
					* R(14 + 8 * t, s * 8, -s * (flare + 37 * t))
				local h = length * (1 - 0.27 * t)
				blade(c, name, if i == 1 then "a" else "s", base, s, h * 0.34, h, h * 0.37)
			end
		end)
	end
end

-- A flowering rosette. The paired outside petals lie almost flat, while
-- the upright central pair frame the new diamond-shaped heart.
local function bloom(host: string, x: number, z: number, size: number, lift: number): Form
	return function(c)
		local p = part(c, host)
		local function flower(root: CFrame, side: number)
			box(
				c,
				"CalyxBud",
				"a",
				root * T(0, 0.16 * size, 0) * R(0, 0, side * 45),
				V(0.41, 0.41, 0.38) * size,
				"shiny"
			)
			pair(function(s)
				for i = 1, 2 do
					local b = root
						* T(side * s * 0.14 * size, 0, (i - 1) * size * 0.19)
						* R(lift + i * 6, 0, -side * s * (if i == 1 then 66 else 29))
					box(
						c,
						"BloomPetal",
						if i == 1 then "s" else "a",
						b * T(0, 0.32 * size, 0),
						V(0.255, 0.81, 0.33) * size,
						nil
					)
				end
			end)
		end
		if x == 0 then
			flower(at(p, 0, 0.47, z), 1)
		else
			pair(function(s)
				flower(at(p, s * x, 0.41, z) * R(0, 0, -s * 20), s)
			end)
		end
	end
end

-- Paired mushroom beds: short stems link the cap and its stepped crown.
local function grove(host: string, spread: number, z: number, size: number, tilt: number): Form
	return function(c)
		local p = part(c, host)
		pair(function(s)
			local root = at(p, s * spread, 0.37, z) * R(11, 0, -s * tilt)
			box(c, "GroveStem", "s", root * T(0, 0.27 * size, 0), V(0.24, 0.75, 0.26) * size, nil)
			box(c, "GroveCap", "a", root * T(0, 0.64 * size, 0), V(1.03, 0.23, 0.86) * size, nil)
			box(c, "GrovePeak", "b", root * T(0, 0.796 * size, 0), V(0.62, 0.19, 0.58) * size, nil)
			box(c, "GroveMark", "s", root * T(-s * 0.07 * size, 0.904 * size, 0), V(0.16, 0.073, 0.21) * size, "shiny")
		end)
	end
end

-- A neck mantle with swept lower tassels. Tufts are deliberately deepest
-- at the shoulder so that the rear edge turns into a short cape.
local function cape(host: string, rows: number, size: number, z: number, rake: number): Form
	return function(c)
		local p = part(c, host)
		pair(function(s)
			for i = 1, rows do
				local t = (i - 1) / math.max(1, rows - 1)
				local root = at(p, s * 0.427, 0.285 - 0.09 * t, z + t * 0.39)
					* R(19 + 10 * t, s * (12 + 14 * t), -s * (rake + 21 * t))
				local h = size * (1 + 0.21 * t)
				box(
					c,
					"Mantle",
					if i % 2 == 1 then "s" else "a",
					root * T(0, 0.31 * h, 0),
					V(0.36 * h, 0.83 * h, 0.35 * h),
					nil
				)
				blade(
					c,
					"MantleCurl",
					if i % 2 == 1 then "a" else "s",
					root * T(0, 0.58 * h, 0) * R(0, 0, -s * 25),
					s,
					0.36 * h,
					0.52 * h,
					0.326 * h
				)
			end
		end)
	end
end

-- A pair of armoured outriggers. The trailing wedge drops down to the
-- shell while the coloured edge projects above the shoulder.
local function plate(host: string, size: number, z: number, rake: number, rows: number): Form
	return function(c)
		local p = part(c, host)
		pair(function(s)
			for i = 1, rows do
				local t = (i - 1) / math.max(1, rows - 1)
				local base = at(p, s * 0.423, 0.26 - 0.18 * t, z + 0.42 * t) * R(-12 - 21 * t, 0, -s * (rake + 17 * t))
				local h = size * (1 - 0.25 * t)
				box(
					c,
					"Spaulder",
					if i == 1 then "a" else "b",
					base * T(0, 0.27 * h, 0),
					V(0.48, 0.8, 0.67) * h,
					"shiny"
				)
				box(c, "PlateRim", "s", base * T(0, 0.68 * h, 0), V(0.56, 0.19, 0.74) * h, "shiny")
				blade(
					c,
					"PlateTooth",
					"a",
					base * T(0, 0.74 * h, 0) * R(23, 0, s * 21),
					s,
					0.32 * h,
					0.46 * h,
					0.43 * h
				)
			end
		end)
	end
end

-- Fins and trills: stout radiating struts, a two-tone streamer between
-- them. Put the root behind the eye even on the hammerhead.
local function fins(host: string, y: number, z: number, size: number, rake: number, spread: number): Form
	return function(c)
		local p = part(c, host)
		pair(function(s)
			for i = 0, 2 do
				local root = at(p, s * 0.413, y - 0.12 * i, z + 0.066 * i)
					* R(12 + i * 9, s * 11, -s * (rake + spread * i))
				local h = size * (1 - i * 0.115)
				local d = h * 0.28
				blade(c, "FlickFin", if i == 1 then "s" else "a", root, s, d * 1.29, h, d * 0.69)
				box(
					c,
					"Ray",
					if i == 1 then "a" else "s",
					root * T(s * d * 0.54, h * 0.42, 0),
					V(0.085 * h, 0.98 * h, 0.195 * h),
					nil
				)
			end
		end)
	end
end

-- Rounded palette-coloured lanterns on reinforced stems.
local function beacons(host: string, x: number, z: number, size: number, tilt: number): Form
	return function(c)
		local p = part(c, host)
		pair(function(s)
			local root = at(p, s * x, 0.36, z) * R(12, 0, -s * tilt)
			box(c, "Feeler", "a", root * T(0, 0.36 * size, 0), V(0.16, 0.93, 0.17) * size, nil)
			local knob = root * T(0, 0.91 * size, 0) * R(0, 0, s * (tilt - 45))
			box(c, "Beacon", "s", knob, V(0.43, 0.43, 0.36) * size, "shiny")
			box(c, "BeaconCore", "a", knob * T(0, 0, -size * 0.18), V(0.24, 0.24, 0.09) * size, "neon")
		end)
	end
end

-- Each leading feather rides its wing hinge. The anchor's local +X
-- runs from shoulder to wrist on both the folded and spread plans.
local function plumes(anchor: string, rays: number, length: number, opening: number, spread: number): Form
	return function(c)
		-- Spread the complete wing around its own shoulder hinge, keeping
		-- painted wing panels together and the tips clear of the torso.
		for _, r in c.recs do
			local p = r.part
			local group = p:GetAttribute(Kit.RIG)
			if group == "WingL" or group == "WingR" then
				local root = c.rigs[group]
				local f = 1 + spread / 100
				local turn = R(0, 0, if group == "WingL" then -opening else opening)
				local cf = p.CFrame
				p.CFrame = T(root) * turn * T((cf.Position - root) * f) * cf.Rotation
				p.Size *= f
			end
		end
		local p = part(c, anchor)
		-- On a folded wing, the outer face points sideways. A spread wing
		-- carries its primaries along the top edge in the membrane plane.
		local folded = c.plan == "bird" or c.speciesId == "hootlet"
		local distal = anchor == "WingLow" or anchor == "WingTip"
		local edge = if folded
			then at(p, 0, 0, 0.5) * R(90, 0, 0)
			elseif distal then at(p, 0.5, 0, 0) * R(0, 0, -90)
			else at(p, if anchor == "WingArm" then 0.286 else 0.125, 0.5, 0)
		local spacing = (
			if distal
				then p.Size.Y * 0.91
				elseif folded then p.Size.X * 0.88
				elseif anchor == "WingArm" then p.Size.X * 0.4
				else p.Size.X * 0.712
		) / rays
		pair(function(s)
			for i = 1, rays do
				local base = edge * T((i - (rays + 1) * 0.5) * spacing, 0, 0)
				local h = length * (1 - 0.23 * (i - 1))
				local w = math.min(spacing * 0.94, h * 0.675)
				local q = tri(
					c,
					"FlightQuill",
					if i % 2 == 1 then "a" else "s",
					base,
					w * 0.5,
					-0.006,
					-w,
					h,
					if folded then 0.28 * h else 0.155 * h,
					nil
				)
				if s > 0 then
					q.CFrame = Kit.mirror(q.CFrame)
				end
				Kit.join(Kit.wingGroup(s), { q })
			end
		end)
	end
end

-- Side handles and looped bracts frame an inset jewel or a bell.
local function scroll(host: string, y: number, z: number, size: number, angle: number): Form
	return function(c)
		local p = part(c, host)
		pair(function(s)
			local root = at(p, s * 0.427, y, z) * R(8, 0, s * angle)
			for i = 0, 2 do
				local base = root * T(s * size * (if i == 1 then 0.63 else 0.32), size * (0.26 - i * 0.26), 0)
				local orn = if i == 1 then V(0.21, 0.68, 0.32) else V(0.78, 0.207, 0.294)
				box(c, "Scroll", if i == 1 then "s" else "a", base, orn * size, "shiny")
			end
			box(
				c,
				"Chime",
				"a",
				root * T(s * size * 0.64, -0.492 * size, 0) * R(0, 0, 45),
				V(0.3, 0.3, 0.35) * size,
				"shiny"
			)
		end)
	end
end

-- Kilncoil already spends forty parts. Re-cut the louvres and raise
-- each flared exhaust above the stack, keeping its base in the shell.
local function kiln(c: Ctx)
	for _, r in c.recs do
		local p = r.part
		if p.Name == "Vane" or p.Name == "Vane2" then
			local d = p.Size.Z * 0.52
			p.CFrame *= T(0, 0, -d * 0.5)
			p.Size = V(p.Size.X, p.Size.Y, p.Size.Z + d)
		elseif p.Name == "Stack" or p.Name == "Stack2" then
			local d = p.Size.Y * 0.29
			p.Size = V(p.Size.X * 0.81, p.Size.Y + d, p.Size.Z * 0.87)
			p.CFrame *= T(0, d * 0.5, 0)
			local lip = part(c, if p.Name == "Stack" then "Lip" else "Lip2")
			lip.CFrame += p.CFrame.UpVector * d
			lip.Size *= V(1.27, 1, 1.13)
		elseif string.match(p.Name, "^Vent") then
			local d = p.Size.Y * 0.68
			p.CFrame *= T(0, d * 0.5, 0)
			p.Size = V(p.Size.X * 0.87, p.Size.Y + d, p.Size.Z)
		end
	end
end

-- The first tail link used to grow back through the armadillo's shell.
-- Shorten the embedded end only. The second joint stays seated.
local function rollshell(c: Ctx)
	local tail = part(c, "Tail")
	local cut = tail.Size.Y * 0.139
	tail.Size -= V(0, cut, 0)
	tail.CFrame *= T(0, cut * 0.5, 0)
	crown("Shell", "Keel", 3, 1.45, 22, -0.143)(c)
end

local function turtle(c: Ctx)
	-- Set both paddles back on the rim. The extra roll from the first
	-- growth pass otherwise plants a tip below the belly in the rest pose.
	for _, r in c.recs do
		local p = r.part
		if string.match(p.Name, "^Flipper") then
			local cf = p.CFrame
			p.CFrame = T(cf.Position + V(0, 0.092, 0)) * R(0, 0, math.sign(cf.X) * 16) * cf.Rotation
		end
	end
	fork("Body", 0.341, 1.47, 21, 0.73, 0.031)(c)
end

local function manta(c: Ctx)
	-- Each half-disc lengthens around its midpoint. Bring the inner
	-- corners out of the body and make room for the full upstroke.
	for _, r in c.recs do
		local p = r.part
		if string.match(p.Name, "^Wing") then
			p.CFrame += V(math.sign(p.CFrame.X) * 0.222, 0, 0)
		end
	end
	beacons("Head", 0.296, 0.015, 0.844, 49)(c)
end

-- The long snout adds a separate nose. Drop one mirrored pair if the
-- full fan would exceed 40 parts, keeping the same 19 to 79 degree sweep.
local fullSpurs = fan("Body", "Spur", 4, 19, 20, 1.41, 0.379, -0.123)
local compactSpurs = fan("Body", "Spur", 3, 19, 30, 1.41, 0.379, -0.123)
local function scaleroll(c: Ctx)
	local build = if #c.recs + 8 > 40 then compactSpurs else fullSpurs
	build(c)
end

local forms: { [string]: Form } = {
	-- Birch
	birch_fawn = fork("Head", 0.21, 1.04, 14, 0.56, -0.01),
	moss_bun = bloom("Head", 0, -0.235, 0.97, 4),
	reedling = plumes("Wing", 3, 0.92, 5, 19),
	puddlehop = bloom("Body", 0.3, 0.23, 1.18, 18),
	acorn_squeak = fan("Head", "AcornRuff", 3, 74, 23, 0.826, 0.142, -0.135),
	barkquill = fan("QuillCoat", "BarkSpike", 4, 24, 21, 1.39, 0.39, -0.13),
	lilynewt = fins("Head", 0.3, 0.06, 0.87, 41, 28),
	fernfox = cape("Body", 3, 0.86, -0.29, 49),
	pebbleback = grove("Body", 0.32, 0.071, 1.09, 24),
	ripple_otter = fan("Head", "Foam", 3, 14, 36, 0.94, 0.17, 0.06),
	hootlet = plumes("Wing", 3, 0.95, 9, 17),
	dambuilder = plate("Body", 0.93, -0.21, 35, 2),
	silverbirch_stag = fan("Neck", "BirchLeaf", 3, 65, 26, 1.35, 0.12, 0.06),
	mosscoat_badger = bloom("Body", 0.337, -0.09, 1.27, 21),
	-- Amber
	dusty_mole = plate("Body", 0.97, -0.265, 46, 1),
	wiggle_grub = beacons("Head", 0.27, 0.084, 0.89, 33),
	lookout_meerkat = fan("Head", "Tuft", 3, 13, 32, 1.28, 0.32, 0.16),
	cheeky_gopher = fan("Body", "DigQuill", 4, 17, 24, 1.48, 0.362, -0.25),
	rollshell = rollshell,
	quarry_shrew = beacons("Head", 0.249, -0.09, 0.92, 17),
	amber_beetle = plate("Body", 1.06, -0.18, 29, 2),
	tunnel_ferret = cape("Body", 3, 0.92, -0.321, 38),
	scaleroll = scaleroll,
	minecart_rat = scroll("Body", 0.209, -0.02, 1.07, 28),
	geode_tortoise = fork("Body", 0.338, 1.3, 36, 0.48, 0.14),
	longsnout = fork("Head", 0.217, 0.97, 24, 0.74, -0.115),
	sunpatch_lynx = fan("Head", "RuffPoint", 2, 47, 54, 1.13, 0.054, 0.13),
	-- Tide
	stripefin = fins("Body", 0.29, -0.09, 1.13, 38, 26),
	pinch_crab = fork("Body", 0.309, 1.33, 18, 0.52, 0.269),
	tidestar = bloom("Head", 0, 0.117, 1.14, 17),
	puff_blowfish = crown("Body", "BlowSpine", 3, 1.41, 14, 0.226),
	shell_hermit = grove("ShellHouse", 0.307, 0, 0.95, 29),
	tide_seal = cape("Head", 2, 0.76, 0.13, 58),
	bubble_jelly = beacons("Body", 0.287, 0.08, 1.21, 47),
	coral_seahorse = fins("Body", 0.257, 0.062, 0.96, 32, 24),
	reef_turtle = turtle,
	inky_octopus = fan("Body", "EarFin", 3, 31, 23, 1.08, 0.274, 0.109),
	hammerhead_pup = crown("Body", "DorsalScythe", 2, 1.34, 36, -0.17),
	manta_glider = manta,
	-- Nocturnal
	pine_bat = plumes("WingArm", 2, 0.86, -12, 26),
	night_moth = plumes("Wing", 3, 1.34, -5, 29),
	striped_skunk = fan("Head", "CheekTuft", 3, 53, 26, 0.89, 0.04, 0.234),
	masked_raccoon = scroll("Body", 0.19, 0.01, 0.94, 21),
	sugar_glider = fan("Body", "FlightFrill", 4, 44, 16, 1.3, 0.21, 0.085),
	firefly_beetle = beacons("Body", 0.439, 0.077, 1.34, 56),
	moon_owl = plumes("WingCovert", 3, 1.04, -39, 22),
	gorge_possum = cape("Body", 2, 0.87, -0.2, 69),
	pine_marten = fan("Head", "MartenTuft", 3, 8, 34, 1.06, 0.31, 0.205),
	howl_wolf = cape("Body", 3, 1.52, -0.258, 28),
	porcupine_grump = crown("Body", "QuillSpike", 3, 1.72, 23, -0.178),
	midnight_puma = plate("Body", 1.15, -0.251, 47, 2),
	-- Forge
	ember_salamander = fins("Head", 0.22, 0.111, 0.98, 27, 31),
	cinder_chick = plumes("Wing", 3, 1.18, 11, 16),
	magma_slime = plate("Dome", 1.15, -0.03, 17, 2),
	coal_piglet = fork("Head", 0.211, 0.96, 13, 0.46, -0.183),
	spark_gecko = beacons("Head", 0.31, 0.118, 0.97, 61),
	lava_crab = plate("Body", 1.24, 0.146, 31, 1),
	bellows_beetle = plate("Body", 1.18, -0.282, 14, 2),
	forge_golem_pup = plate("Body", 1.29, -0.18, 56, 1),
	flare_fennec = fan("Head", "Blaze", 4, 69, 19, 1.08, 0.19, 0.19),
	kiln_tortoise = plate("Body", 1.22, -0.289, 27, 2),
	-- Grotto
	spore_snail = grove("Shell", 0.354, 0.02, 1.21, 41),
	cap_toad = bloom("MushroomCap", 0.309, -0.136, 1.29, 8),
	glow_newt = fan("Head", "Frill", 3, 35, 32, 1.03, 0.167, 0.126),
	pale_cavefish = fins("Body", 0.25, 0.11, 1.55, 8, 28),
	frillgill_axolotl = grove("Head", 0.26, 0.139, 0.91, 24),
	puffcap_frog = grove("Body", 0.371, 0.274, 1.23, 36),
	olm_drifter = crown("Head", "PlumeGill", 3, 0.973, 11, 0.169),
	lantern_salamander = fork("Body", 0.364, 1.18, 29, 0.69, -0.218),
	fungus_tortoise = bloom("Body", 0.382, 0.038, 1.17, 26),
	-- Polar
	snow_penguin = cape("Head", 2, 0.76, 0.033, 65),
	arctic_kit = fan("Body", "IceCape", 4, 19, 25, 1.458, 0.374, -0.191),
	puffin_scout = crown("Head", "CrestFeather", 3, 1.07, 16, 0.108),
	walrus_pup = fork("Head", 0.336, 1.24, 37, 0.67, 0.17),
	snow_hare = fan("Head", "SnowBun", 3, 51, 31, 1.04, 0.06, 0.223),
	-- Sanctum
	shrine_sparrow = plumes("Wing", 2, 1.02, 9, 23),
	temple_mouse = scroll("Body", 0.123, 0.103, 1.014, 8),
	jade_carp = fins("Body", 0.261, -0.186, 1.307, 31, 35),
	guardian_lion_pup = crown("Head", "SunTuft", 3, 1.58, 24, 0.27),
	-- Specialists
	glimmeye = plumes("WingTip", 1, 0.87, -6, 27),
	sproutling = bloom("Body", 0.409, 0.007, 1.16, 33),
	honey_queen = plumes("WingLow", 1, 1.32, -8, 27),
	jarling = scroll("Body", 0.313, 0, 1.217, 6),
	glowball_scarab = fan("Body", "Carapace", 3, 8, 26, 1.41, 0.337, 0.064),
	tidepool_slime = fork("Dome", 0.389, 0.89, 49, 0.52, 0.38),
	glowlure_angler = fins("Body", 0.301, 0.032, 1.42, 48, 31),
	sap_slime = fan("Dome", "Needle", 2, 18, 37, 1.23, 0.122, 0.077),
	will_o_wisp = fan("Body", "Flicker", 4, 8, 21, 1.13, 0.226, 0.158),
	cobble_golem = crown("Head", "Crag", 2, 0.98, 28, 0.21),
	glowcap_slime = bloom("GlowCap", 0.36, -0.094, 0.984, 4),
	capling = bloom("CapTop", 0, -0.046, 1.33, 8),
	snapbloom = fan("Head", "PetalFlare", 4, 19, 29, 1.134, 0.176, 0.002),
	frost_slime = fan("Body", "IcePlume", 3, 17, 18, 1.33, 0.417, 0.031),
	drift_pika = grove("Body", 0.384, 0.197, 1.26, 49),
	orrery_beetle = beacons("Body", 0.4, 0.032, 1.02, 71),
	gilded_slime = scroll("Dome", 0.139, 0.101, 1.16, 38),
	giltbun = fan("Head", "JewelFeather", 3, 67, 21, 1.07, 0.138, 0.223),
	shardling = plate("Body", 1.183, -0.239, 51, 2),
	glintfox = fan("Body", "RayShard", 1, 49, 0, 1.39, 0.226, -0.174),
	lantern_watchcat = fan("Head", "Torch", 2, 21, 48, 1.35, 0.32, 0.213),
	prismquill = crown("QuillCoat", "PrismSail", 2, 1.48, 24, -0.273),
	radiant_sentinel = fan("Head", "HelmBlade", 1, 32, 0, 1.54, 0.335, 0.168),
	gildhorn_stag = fan("Neck", "GoldPinion", 3, 36, 32, 1.24, 0.054, 0.16),
	kilncoil = kiln,
}

return function(c: Ctx)
	local form = forms[c.speciesId]
	if form then
		form(c)
	end
end
