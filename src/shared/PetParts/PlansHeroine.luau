--!strict
-- Original chibi pets built from the same stepped blocks and glossy eyes as the bestiary.
-- All dimensions are in pet space, before PetBuilder scales and centres the model.

local Kit = require(script.Parent.Kit)

type Anatomy = Kit.Anatomy
type Ctx = Kit.Ctx
type PlanFn = Kit.PlanFn

local T, R = Kit.T, Kit.R
local box, pair = Kit.box, Kit.pair

local CLOUD_SKIN = Color3.fromHex("#F8C3A1")
local MOON_SKIN = Color3.fromHex("#E9B79A")
local AURORA_SKIN = Color3.fromHex("#F1B1A5")
local CLOUD_HAIR = Color3.fromHex("#B66342")
local MOON_HAIR = Color3.fromHex("#282330")
local AURORA_HAIR = Color3.fromHex("#AE4A72")
local CLOUD_BOOT = Color3.fromHex("#397AAB")
local MOON_BOOT = Color3.fromHex("#181A23")
local AURORA_BOOT = Color3.fromHex("#287B84")

local function clothes(ctx: Ctx, cloud: boolean, maid: boolean)
	-- Each outfit has its own profile below the wings.
	box(ctx, "Body", "b", T(0, 1.625, 0.0325), Vector3.new(0.95, 1.25, 0.765), "solid")
	if cloud then
		box(ctx, "Skirt", "b", T(0, 1.03, 0), Vector3.new(1.49, 0.56, 1.02), "solid")
	elseif maid then
		box(ctx, "Skirt", "b", T(0, 0.969, 0.08), Vector3.new(1.56, 0.778, 0.94), "solid")
		box(ctx, "Petticoat", "s", T(0, 0.58, 0.08), Vector3.new(1.68, 0.14, 1.03), "mark")
	else
		box(ctx, "Skirt", "b", T(0, 1.107, 0.045), Vector3.new(1.29, 0.564, 0.86), "solid")
		box(ctx, "Overskirt", "b", T(0, 0.71, 0), Vector3.new(2.01, 0.51, 1.045), "solid")
		box(ctx, "Waistband", Color3.fromHex("#FFCD63"), T(0, 1.359, 0.046), Vector3.new(1.368, 0.13, 0.944), "mark")
	end
	if maid then
		box(ctx, "Apron", "s", T(0, 1.03, 0.56), Vector3.new(1.14, 0.572, 0.12), "mark")
		box(ctx, "ApronBib", "s", T(0, 1.625, 0.429), Vector3.new(0.58, 0.787, 0.152), "mark")
	elseif cloud then
		local strap = box(
			ctx,
			"SatchelStrap",
			CLOUD_BOOT,
			T(-0.103, 1.648, 0.468) * R(0, 0, 43),
			Vector3.new(0.105, 1.115, 0.154),
			"mark"
		)
		-- One continuous loop from the clasp side over the shoulder and around the opposite hip.
		local shoulder =
			box(ctx, "SatchelShoulder", CLOUD_BOOT, T(-0.461, 2.087, 0.045), Vector3.new(0.113, 0.102, 1.075), "mark")
		local back = box(
			ctx,
			"SatchelBack",
			CLOUD_BOOT,
			T(0.126, 1.522, -0.439) * R(0, 0, 48),
			Vector3.new(0.117, 1.63, 0.218),
			"mark"
		)
		local hip = box(ctx, "SatchelHip", CLOUD_BOOT, T(0.719, 0.948, -0.015), Vector3.new(0.138, 0.12, 1.202), "mark")
		local bag = box(ctx, "Satchel", "s", T(0.382, 1.10, 0.573), Vector3.new(0.635, 0.552, 0.241), "solid")
		local clasp =
			box(ctx, "SatchelClasp", "a", T(0.382, 1.145, 0.718) * R(0, 0, 45), Vector3.new(0.17, 0.17, 0.10), "mark")
		Kit.oneSided("satchel", { strap, shoulder, back, hip, bag, clasp })
	else
		box(ctx, "CoatHem", "s", T(0, 0.386, 0.006), Vector3.new(2.70, 0.30, 1.14), "mark")
		box(ctx, "CoatPlacket", "s", T(0, 1.087, 0.484), Vector3.new(0.21, 1.25, 0.22), "mark")
		box(ctx, "Capelet", "s", T(0, 1.942, 0.101), Vector3.new(1.31, 0.29, 0.755), "solid")
		box(ctx, "Brooch", "a", T(0, 1.72, 0.494) * R(0, 0, 45), Vector3.new(0.23, 0.23, 0.12), "mark")
	end
end

local function limbs(ctx: Ctx, A: Anatomy, skin: Color3, boot: Color3, cloud: boolean, maid: boolean)
	pair(function(side: number)
		local x = side * (if cloud then 0.38 else 0.34)
		local foot = T(x, 0.145, 0.12)
		box(ctx, "Foot", boot, foot, Vector3.new(0.42, 0.29, 0.62), "solid")
		if maid or cloud then
			box(
				ctx,
				"Leg",
				if maid then "s" else boot,
				T(x, if maid then 0.397 else 0.5, 0),
				Vector3.new(0.32, if maid then 0.397 else 0.66, 0.40),
				"solid"
			)
		end

		table.insert(A.feet, foot)

		-- The relaxed arms leave the face and skirt visible in a small card.
		local shoulder =
			T(side * 0.525, 1.93, if maid then -0.018 elseif ctx.speciesId == "sir_briar" then -0.034 else -0.054)
		local arm = shoulder * R(0, 0, side * (if maid then 42 elseif cloud then 37 else 40))
		box(ctx, "Arm", "b", arm * CFrame.new(0, -0.29, 0), Vector3.new(0.278, 0.81, 0.328), "solid")
		if maid then
			box(ctx, "SleeveCuff", "s", arm * CFrame.new(0, -0.645, 0), Vector3.new(0.355, 0.174, 0.407), "mark")
		end
		box(ctx, "Hand", skin, arm * CFrame.new(0, -0.787, 0), Vector3.new(0.206, 0.26, 0.255), "solid")
	end)
end

local function hairAndFace(ctx: Ctx, A: Anatomy, skin: Color3, hair: Color3, cloud: boolean, maid: boolean)
	-- Long side locks and a parted fringe frame the face. The upper lid reaches past
	-- the iris at the outer corner. PetBuilder supplies the same glint as other pets.
	-- Keep the back edge of the bob ahead of the entire wing stroke. Side locks
	-- carry the length, leaving a channel behind each shoulder.
	local hairFront = if maid then 0.332 else 0.281
	local hairRear = if maid then 0.433 elseif cloud then 0.355 else 0.371
	local backHeight = if maid then 1.36 elseif cloud then 1.235 else 1.273
	box(
		ctx,
		"HairBack",
		hair,
		T(0, 3.54 - backHeight / 2, (hairFront - hairRear) / 2),
		Vector3.new(if cloud then 1.85 else 1.938, backHeight, hairRear + hairFront),
		"solid"
	)
	box(ctx, "HairCap", hair, T(0, 3.446, 0.114), Vector3.new(2.026, 0.438, 1.186), "solid")
	A.eyeMode = "fixed"
	local smiling = not maid and not cloud
	local d = if maid then 0.239 elseif cloud then 0.305 else 0.40
	if smiling then
		ctx.flags.eyeStyle = "blind" -- the closed-lid path, tilted corners for Aurora
		ctx.flags.smilingLids = true
	end
	A.eyeScale = d / (0.32 * A.headSize.Y)
	ctx.flags.eyeBg = skin
	ctx.pal.eye = Color3.fromHex(if maid then "#594361" elseif cloud then "#255787" else "#136A69")
	local dark = Color3.fromHex("#261D32")
	local y = 2.766
	pair(function(side: number)
		-- An actual triangular fringe has a flat seam under the cap. Its point
		-- clears the outside of the eyelash, even on the courier's raised brow.
		Kit.wingTri(
			ctx,
			"Bangs",
			hair,
			T(0, 3.23, 0.676),
			side * 0.905,
			0,
			-side * 0.905,
			if maid then -0.181 elseif cloud then -0.143 else -0.202,
			0.152,
			"solid"
		)
		box(
			ctx,
			"HairLock",
			hair,
			T(
				side * (if cloud then 0.954 else 0.983),
				if cloud then 2.67 elseif maid then 2.455 else 2.52,
				if maid then 0.543 else 0.517
			) * R(0, 0, side * (if maid then 3 else 9)),
			Vector3.new(
				if maid then 0.354 else 0.316,
				if cloud then 1.36 elseif maid then 1.91 else 1.80,
				if maid then 0.534 else 0.58
			),
			"solid"
		)
		local x = side * 0.435
		if smiling then
			table.insert(A.eyePos, T(x, y, 0.667))
			return
		end
		box(
			ctx,
			"Sclera",
			Color3.fromHex("#FFF5EC"),
			T(x + side * 0.02, y, 0.662),
			Vector3.new(0.392, d - 0.078, 0.11),
			"mark"
		)
		local angle = if maid then -3 else 15
		local lift = if maid then 0.143 else 0.197
		box(
			ctx,
			"Lash",
			dark,
			T(x + side * 0.034, y + lift, 0.734) * R(0, 0, side * angle),
			Vector3.new(0.437, 0.079, 0.197),
			"mark"
		)
		table.insert(A.eyePos, T(x, y, 0.708))
	end)
	box(
		ctx,
		"Mouth",
		Color3.fromHex("#8B485C"),
		T(0, 2.524, 0.667),
		Vector3.new(if maid then 0.182 else 0.126, 0.052, 0.08),
		"mark"
	)
	if smiling then
		pair(function(side: number)
			box(
				ctx,
				"Smile",
				Color3.fromHex("#8B485C"),
				T(side * 0.101, 2.552, 0.674) * R(0, 0, side * 26),
				Vector3.new(0.122, 0.052, 0.086),
				"mark"
			)
		end)
	end
	if maid then
		box(ctx, "Headband", "s", T(0, 3.693, 0.44), Vector3.new(1.19, 0.42, 0.73), "mark")
		pair(function(side: number)
			-- The outer loops of her folded linen bonnet stand proud of the hair.
			box(
				ctx,
				"Ribbon",
				"s",
				T(side * 1.066, 3.576, -0.04) * R(0, 0, side * 37),
				Vector3.new(0.69, 0.53, 0.87),
				"mark"
			)
			box(
				ctx,
				"Ruffle",
				"s",
				T(side * 0.77, 3.655, 0.467) * R(0, 0, -side * 33),
				Vector3.new(0.72, 0.39, 0.75),
				"mark"
			)
		end)
	elseif cloud then
		-- Low twin buns leave the blue post cap and its gold visor unobstructed.
		pair(function(side: number)
			box(
				ctx,
				"HairBun",
				hair,
				T(side * 1.028, 2.93, -0.060) * R(0, 0, side * 26),
				Vector3.new(0.56, 0.66, 0.674),
				"solid"
			)
		end)
		box(ctx, "HairPostCap", CLOUD_BOOT, T(0, 3.763, 0.169), Vector3.new(1.72, 0.49, 1.146), "solid")
		box(ctx, "HairVisor", "a", T(0, 3.577, 0.682) * R(-9, 0, 0), Vector3.new(1.79, 0.125, 0.434), "mark")
	else
		local gold = Color3.fromHex("#FFCD63")
		box(ctx, "CrownBand", gold, T(0, 3.584, 0.651), Vector3.new(1.68, 0.19, 0.25), "mark")
		box(ctx, "CrownGem", "s", T(0, 3.757, 0.71) * R(0, 0, 45), Vector3.new(0.469, 0.469, 0.215), "mark")
		pair(function(side: number)
			box(
				ctx,
				"CrownPoint",
				gold,
				T(side * 0.74, 3.756, 0.642) * R(0, 0, -side * 38),
				Vector3.new(0.28, 0.61, 0.226),
				"mark"
			)
		end)
		local braid = {
			box(ctx, "Braid", hair, T(1.08, 2.57, 0.085) * R(0, 0, 21), Vector3.new(0.40, 1.21, 0.445), "solid"),
			box(ctx, "BraidTie", "a", T(1.285, 2.08, 0.085) * R(0, 0, 21), Vector3.new(0.45, 0.16, 0.504), "mark"),
		}
		Kit.oneSided("side_braid", braid)
	end
end

local function fairyWings(ctx: Ctx, cloud: boolean, maid: boolean)
	local upperPaint = if cloud
		then Color3.fromHex("#D3F3FE")
		elseif maid then Color3.fromHex("#CFC0FD")
		else Color3.fromHex("#A8F1DD")
	local lowerPaint = if cloud
		then Color3.fromHex("#8DCBEC")
		elseif maid then Color3.fromHex("#9D87D2")
		else Color3.fromHex("#7AC8F0")
	-- Work in the plane of the wing. The two faces share a radial edge,
	-- with the colour change reading as a vein from shoulder to tip.
	pair(function(side: number)
		local root = T(side * 0.378, if cloud then 1.68 else 1.746, if maid then -0.39 else -0.402)
		local wingParts
		if cloud then
			-- A streamlined feather, with the swept point above the satchel.
			local frame = Kit.wingFrame(root.Position, side, Vector3.new(1, 0.315, 0.354), Vector3.new(0, -1, -0.243))
			wingParts = {
				Kit.wingTri(ctx, "FairyWing", upperPaint, frame, 1.45, 0, -1.56, 1.05, 0.14, "solid"),
				Kit.wingTri(ctx, "FairyWingTip", lowerPaint, frame, 1.14, 0, -1.245, -0.69, 0.14, "solid"),
			}
		elseif maid then
			-- Lilac fan with a pale leading edge, pressed low like a folded apron.
			local frame = Kit.wingFrame(root.Position, side, Vector3.new(1, -0.38, 0.465), Vector3.new(0, -1, 0.06))
			wingParts = {
				Kit.wingTri(ctx, "FairyWing", upperPaint, frame, 1.27, 0, -1.39, 0.89, 0.14, "solid"),
				Kit.wingTri(ctx, "FairyWingTip", lowerPaint, frame, 1.525, 0, -1.645, -0.92, 0.14, "solid"),
			}
		else
			-- A high, ice-cut butterfly silhouette framing the tiara.
			local frame = Kit.wingFrame(root.Position, side, Vector3.new(1, -0.11, 0.40), Vector3.new(0, -1, -0.058))
			wingParts = {
				Kit.wingTri(ctx, "FairyWing", upperPaint, frame, 1.33, 0, -1.43, 2.03, 0.155, "solid"),
				Kit.wingTri(ctx, "FairyWingTip", lowerPaint, frame, 1.352, 0, -1.455, -0.805, 0.155, "solid"),
			}
		end
		Kit.rig(ctx, Kit.wingGroup(side), root.Position, wingParts)
	end)
end

-- Princess Boris has a pointed beard and a swept quiff above a tiny, tiered rose dress.
-- Neon diamonds ride the front faces, keeping the glints visible even in a still card.
local function briar(ctx: Ctx, A: Anatomy)
	local skin, hair = Color3.fromHex("#DEA17D"), Color3.fromHex("#472939")
	local rose = Color3.fromHex("#B91B58")
	local v = Vector3.new
	pair(function(side: number)
		local root = T(side * 0.378, 1.746, -0.402)
		local frame = Kit.wingFrame(root.Position, side, v(1, 0.08, 0.345), v(0, -1, -0.078))
		Kit.rig(ctx, Kit.wingGroup(side), root.Position, {
			Kit.wingTri(ctx, "FairyWing", Color3.fromHex("#9DE8F5"), frame, 1.425, 0, -1.53, 0.82, 0.14, "solid"),
			Kit.wingTri(ctx, "FairyWingTip", Color3.fromHex("#AB85ED"), frame, 1.01, 0, -1.115, -0.63, 0.14, "solid"),
			box(
				ctx,
				"FairyWingSpark",
				Color3.fromHex("#FFF5A5"),
				frame * CFrame.new(1.18, 0.31, -side * 0.085) * R(0, 0, 45),
				v(0.266, 0.266, 0.087),
				"neon"
			),
		})
	end)
	A.body, A.bodySize = T(0, 1.625, 0.0325), v(0.95, 1.25, 0.765)
	box(ctx, "Body", "b", A.body, A.bodySize, "solid")
	box(ctx, "Skirt", "b", T(0, 1.044, 0.058), v(1.43, 0.765, 0.928), "solid")
	box(ctx, "Flounce", "b", T(0, 0.6, 0.03), v(1.82, 0.37, 1.014), "solid")
	box(ctx, "Petticoat", "s", T(0, 0.366, 0.018), v(1.96, 0.246, 1.089), "mark")
	box(ctx, "Sash", rose, T(0, 1.209, 0.053), v(1.482, 0.161, 0.968), "mark")
	pair(function(side: number)
		box(ctx, "Bow", "s", T(side * 0.282, 1.22, 0.599) * R(0, 0, side * 13), v(0.457, 0.403, 0.195), "mark")
	end)
	box(ctx, "Knot", "a", T(0, 1.22, 0.71) * R(0, 0, 45), v(0.266, 0.266, 0.182), "mark")
	limbs(ctx, A, skin, rose, false, false)
	A.neck = T(0, 2.04, 0)
	A.head, A.headSize = T(0, 2.789, 0.261), v(1.92, 1.38, 0.812)
	A.size = 3.9
	box(ctx, "Head", skin, A.head, v(1.74, 1.16, A.headSize.Z), "solid")
	box(ctx, "HairBack", hair, T(0, 2.925, -0.045), v(1.84, 1.23, 0.65), "solid")
	box(ctx, "HairCap", hair, T(0, 3.47, 0.136), v(1.96, 0.381, 1.123), "solid")
	local sweep = box(
		ctx,
		"HairQuiff",
		Color3.fromHex("#733640"),
		T(-0.14, 3.625, 0.464) * R(0, 0, 10),
		v(1.29, 0.447, 0.641),
		"solid"
	)
	local curl = box(ctx, "HairCurl", hair, T(0.388, 3.635, 0.512) * R(0, 0, -20), v(0.754, 0.437, 0.582), "solid")
	Kit.oneSided("swept_quiff", { sweep, curl })
	A.eyeMode = "fixed"
	A.eyeScale = 0.234 / (0.32 * A.headSize.Y)
	ctx.flags.eyeBg = skin
	ctx.pal.eye = Color3.fromHex("#124D58")
	pair(function(side: number)
		box(ctx, "HairLock", hair, T(side * 0.867, 2.855, 0.285), v(0.24, 0.996, 0.916), "solid")
		box(ctx, "Sclera", Color3.fromHex("#FFF6EF"), T(side * 0.42, 2.82, 0.665), v(0.398, 0.174, 0.11), "mark")
		box(ctx, "Brow", hair, T(side * 0.42, 3.076, 0.717) * R(0, 0, side * 16), v(0.535, 0.127, 0.186), "mark")
		table.insert(A.eyePos, T(side * 0.391, 2.82, 0.708))
		box(ctx, "Moustache", hair, T(side * 0.614, 2.436, 0.834) * R(0, 0, side * 10), v(1.15, 0.21, 0.216), "solid")
	end)
	box(ctx, "Nose", Color3.fromHex("#F3AC83"), T(0, 2.61, 0.805), v(0.282, 0.217, 0.327), "solid")
	box(ctx, "Beard", hair, T(0, 2.276, 0.454), v(2.10, 0.556, 0.671), "solid")
	box(ctx, "BeardTip", hair, T(0, 2.085, 0.57) * R(0, 0, 45), v(0.80, 0.80, 0.54), "solid")
end

local function heroine(ctx: Ctx, A: Anatomy)
	if ctx.speciesId == "sir_briar" then
		briar(ctx, A)
		return
	end
	local cloud = ctx.speciesId == "cloud_courier"
	local maid = ctx.speciesId == "moon_maid"
	assert(cloud or maid or ctx.speciesId == "aurora_princess", "Unknown heroine recipe")
	local skin = if cloud then CLOUD_SKIN elseif maid then MOON_SKIN else AURORA_SKIN
	local hair = if cloud then CLOUD_HAIR elseif maid then MOON_HAIR else AURORA_HAIR
	local boot = if cloud then CLOUD_BOOT elseif maid then MOON_BOOT else AURORA_BOOT

	fairyWings(ctx, cloud, maid)
	clothes(ctx, cloud, maid)
	limbs(ctx, A, skin, boot, cloud, maid)
	A.body, A.bodySize = T(0, 1.625, 0.0325), Vector3.new(0.95, 1.25, 0.765)
	A.neck = T(0, 2.04, 0)
	A.head, A.headSize = T(0, 2.789, 0.261), Vector3.new(1.92, 1.38, 0.812)
	-- The hair covers the top and sides. Keep a single inset face panel behind the fringe.
	box(ctx, "Head", skin, A.head, Vector3.new(1.74, 1.16, A.headSize.Z), "solid")
	A.size = 3.9
	hairAndFace(ctx, A, skin, hair, cloud, maid)
end

local plans: { [string]: PlanFn } = { heroine = heroine }
return plans
