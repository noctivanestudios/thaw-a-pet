--!strict
-- Divine bestiary silhouettes. Dimensions are in recipe space, with +f facing the player.
local Kit = require(script.Parent.Kit)
local Features = require(script.Parent.Features)

type Ctx = Kit.Ctx
type Anatomy = Kit.Anatomy
local plans: { [string]: Kit.PlanFn } = {}
local T, R, V = Kit.T, Kit.R, Kit.V
local box, mass, seg, pair = Kit.box, Kit.mass, Kit.seg, Kit.pair
local size = Vector3.new
local hex = Color3.fromHex
local gilt, light, ink = hex("FFB841"), hex("FFF2AC"), hex("322336")

-- Tilt the brow above each eye but preserve the rectangular glints and the
-- catalogue iris colour. The highest edge on the outside gives a steady gaze.
local function gaze(ctx: Ctx, a: Anatomy, x: number, y: number, d: number, rim: Color3?, brow: Color3)
	local at = a.head * T(0, y, a.headSize.Z / 2)
	a.eyeMode = "fixed"
	a.eyeScale = d / (0.32 * math.min(a.headSize.X, a.headSize.Y))
	ctx.flags.eyeRim = rim
	ctx.flags.eyeRimGrow = 0.26
	ctx.flags.eyeFrameSnug = true
	pair(function(s)
		table.insert(a.eyePos, at * T(s * x, 0, 0))
	end)
	Features.eyes(ctx, a)
	pair(function(s)
		box(
			ctx,
			"Brow",
			brow,
			at
				* T(s * (x + d * 0.06), d * (if rim then 0.84 else 0.74), 0.029)
				* R(0, 0, (if ctx.flags.eyeStyle == "glow" then 26 else 14) * s),
			size(1.19 * d, d * 0.25, 0.16),
			"mark"
		)
	end)
end

-- A low, broad jade fortress. The four corner teeth anchor the stepped
-- silhouette. Its centre can grow independently of the rim at five stars.
function plans.templeback(ctx: Ctx, a: Anatomy)
	local jade, deep, celadon, spring = hex("148578"), hex("123F4D"), hex("B5E4BA"), hex("68FFF0")
	a.body, a.bodySize = T(0, 1.15, -0.15), size(3.69, 1.44, 3.32)
	mass(ctx, "Body", jade, a.body, a.bodySize)
	box(ctx, "ShellBand", gilt, T(0, 0.87, -0.15), size(3.86, 0.18, 3.51))
	box(ctx, "Plinth", deep, T(0, 1.68, -0.15), size(3.9, 0.26, 3.5))
	pair(function(s)
		for _, f in { 0.97, -1.23 } do
			box(ctx, "Leg", deep, T(s * 1.34, 0.48, f), size(0.79, 0.96, 0.79))
			box(ctx, "Foot", celadon, T(s * 1.34, 0.17, f + 0.06), size(0.87, 0.34, 0.89))
			box(ctx, "Bastion", jade, T(s * 1.7, 2.06, f) * R(0, 0, -s * 19), size(0.48, 1.02, 0.56))
			box(ctx, "Cap", gilt, T(s * 1.88, 2.58, f) * R(0, 0, -s * 19), size(0.32, 0.38, 0.38))
		end
	end)
	pair(function(s)
		box(ctx, "Shield", gilt, T(s * 1.84, 1.31, -0.14) * R(45, 0, 0), size(0.19, 0.58, 0.58))
	end)
	a.head, a.headSize = T(0, 1.18, 1.86), size(1.76, 1.29, 1.32)
	mass(ctx, "Head", celadon, a.head, a.headSize)
	gaze(ctx, a, 0.48, 0.01, 0.395, nil, deep)
	box(ctx, "Muzzle", "s", T(0, 0.94, 2.56), size(0.66, 0.34, 0.37))
	box(ctx, "Diadem", gilt, T(0, 1.63, 2.46) * R(0, 0, 45), size(0.29, 0.29, 0.2))
	if ctx.has.temple_shell then
		box(ctx, "TempleStep", "s", T(0, 1.91, -0.15), size(2.71, 0.29, 2.5))
		box(ctx, "TempleStep", deep, T(0, 2.33, -0.15), size(1.68, 0.65, 1.68))
		box(ctx, "TempleStep", spring, T(0, 2.33, -0.15), size(0.59, 0.57, 1.73), "neon")
		box(ctx, "TempleRoof", gilt, T(0, 2.67, -0.15), size(2.66, 0.19, 2.39))
		box(ctx, "TempleStep", jade, T(0, 2.92, -0.15), size(1.21, 0.41, 1.25))
		box(ctx, "TempleRoof", gilt, T(0, 3.16, -0.15), size(1.97, 0.19, 1.85))
		box(ctx, "TempleFinial", deep, T(0, 3.37, -0.15), size(0.79, 0.32, 0.82))
		box(ctx, "TempleFinial", spring, T(0, 3.89, -0.15) * R(0, 0, 45), size(0.71, 0.71, 0.54), "neon")
	end
end

function plans.dawnmane_qilin(ctx: Ctx, a: Anatomy)
	local ember, flame, coral = hex("951D45"), hex("FF4B27"), hex("FF8433")
	a.body, a.bodySize = T(0, 2.01, 0), size(1.53, 1.54, 2.75)
	mass(ctx, "Body", "b", a.body, a.bodySize)
	pair(function(s)
		for _, f in { 0.97, -0.96 } do
			box(ctx, "Leg", ember, T(s * 0.51, 0.89, f), size(0.42, 1.76, 0.46))
			box(ctx, "Foot", gilt, T(s * 0.51, 0.2, f + 0.04), size(0.51, 0.4, 0.63))
		end
	end)
	box(ctx, "Neck", "s", T(0, 2.83, 1.21) * R(-24, 0, 0), size(1.15, 2.18, 1.02))
	a.head, a.headSize = T(0, 3.78, 1.68), size(1.75, 1.47, 1.44)
	mass(ctx, "Head", "b", a.head, a.headSize)
	gaze(ctx, a, 0.51, 0.05, 0.42, nil, ember)
	box(ctx, "Snout", "s", T(0, 3.49, 2.55), size(0.77, 0.53, 0.72))
	box(ctx, "Nose", ink, T(0, 3.6, 2.89), size(0.47, 0.22, 0.18), "mark")
	seg(ctx, "Tail", ember, V(0, 2.24, -1.11), V(0, 2.99, -1.87), 0.78)
	seg(ctx, "TailFlame", flame, V(0, 2.84, -1.76), V(0, 3.59, -2.87), 1.06)
	seg(ctx, "TailFlame", gilt, V(0, 3.41, -2.69), V(0, 4.51, -3.21), 0.66)
	pair(function(s)
		box(ctx, "Ear", ember, T(s * 0.93, 4.09, 1.44) * R(21, 0, -s * 55), size(0.34, 0.85, 0.38))
		seg(ctx, "Mane", ember, V(s * 0.59, 2.51, 1.01), V(s * 1.27, 3.17, -0.37), 0.61)
		seg(ctx, "Mane", flame, V(s * 0.63, 3.21, 1.52), V(s * 1.59, 3.93, -0.32), 0.53)
		if ctx.has.horns_straight then
			seg(ctx, "Antler", ember, V(s * 0.44, 4.24, 1.67), V(s * 1.26, 5.11, 1.06), 0.32)
			seg(ctx, "Horn", gilt, V(s * 1.26, 5.01, 1.1), V(s * 1.56, 6.22, 0.63), 0.24)
			seg(ctx, "Horn", light, V(s * 1.3, 5.21, 1.01), V(s * 2.12, 5.74, 1.38), 0.19, "neon")
		end
		if ctx.has.sun_crown then
			seg(ctx, "SunSpike", coral, V(s * 0.33, 3.97, 1.24), V(s * 0.68, 5.03, -0.42), 0.4)
		end
	end)
	if ctx.has.sun_crown then
		box(ctx, "SunSpike", light, T(0, 4.54, 2.15) * R(0, 0, 45), size(0.59, 0.59, 0.45), "neon")
	end
	if ctx.has.scales_gold then
		box(ctx, "Scale", gilt, T(0, 2.51, 1.72) * R(-24, 0, 45), size(0.65, 0.65, 0.24))
	end
end

-- A rising fluke, paired luminous streamers and an amber lure carried ahead
-- of the face. Keep the lanterns on the body so the flippers can beat freely.
function plans.lanternwhale(ctx: Ctx, a: Anatomy)
	local night, blue, cyan, flame = hex("222354"), hex("3864BF"), hex("53FFEB"), hex("FFBB47")
	a.body, a.bodySize = T(0, 1.22, 0.61), size(2.19, 1.81, 2.95)
	mass(ctx, "Body", night, a.body, a.bodySize)
	a.head, a.headSize = a.body, a.bodySize
	gaze(ctx, a, 0.64, 0.15, 0.43, cyan, blue)
	box(ctx, "Belly", "s", T(0, 0.64, 0.66), size(2.09, 0.45, 3))
	box(ctx, "Mouth", blue, T(0, 0.9, 2.1), size(0.85, 0.11, 0.16))
	box(ctx, "Belly", cyan, T(0, 0.48, 0.58), size(1.74, 0.34, 2.52), "neon")
	seg(ctx, "Tail", blue, V(0, 1.17, -0.65), V(0, 1.39, -1.78), 1.12)
	seg(ctx, "Tail", night, V(0, 1.26, -1.63), V(0, 2.56, -2.54), 0.61)
	pair(function(s)
		seg(ctx, "Fluke", blue, V(s * 0.06, 2.39, -2.46), V(s * 1.27, 2.96, -2.95), 0.56)
		seg(ctx, "Fluke", cyan, V(s * 1.15, 2.93, -2.87), V(s * 1.57, 3.33, -3.41), 0.28, "neon")
		seg(ctx, "Flipper", blue, V(s * 0.92, 1.13, 0.51), V(s * 2.05, 1.52, -0.5), 0.52)
		seg(ctx, "Flipper", cyan, V(s * 1.98, 1.47, -0.43), V(s * 2.32, 1.98, -1.17), 0.23, "neon")
		box(ctx, "Gill", blue, T(s * 1.094, 1.1, 1.49) * R(19, 0, 0), size(0.105, 0.48, 0.16))
		box(ctx, "Gill", blue, T(s * 1.094, 1.09, 1.14) * R(19, 0, 0), size(0.105, 0.37, 0.13))
		box(ctx, "Stripe", cyan, T(s * 1.08, 1.49, 0.94) * R(8, 0, 0), size(0.12, 0.11, 1.69), "neon")
		if ctx.has.lantern_fin then
			box(ctx, "Chain", gilt, T(s * 1.03, 0.65, -0.47), size(0.12, 1.09, 0.12))
			box(ctx, "Lantern", flame, T(s * 1.03, 0.09, -0.47) * R(0, 0, 45), size(0.35, 0.35, 0.38), "neon")
		end
	end)
	if ctx.has.lantern_fin then
		seg(ctx, "Fin", blue, V(0, 1.99, 0.25), V(0, 2.72, -0.65), 0.4)
		seg(ctx, "Stalk", gilt, V(0, 1.93, 1.27), V(0, 3.03, 1.84), 0.19)
		seg(ctx, "Stalk", gilt, V(0, 3.03, 1.84), V(0, 3.03, 2.58), 0.17)
		box(ctx, "LanternCap", blue, T(0, 2.93, 2.58), size(0.54, 0.16, 0.54))
		box(ctx, "Lantern", flame, T(0, 2.64, 2.58), size(0.44, 0.51, 0.44), "neon")
		box(ctx, "LanternCap", gilt, T(0, 2.37, 2.58), size(0.54, 0.12, 0.54))
	end
end

function plans.wandering_bellshrine(ctx: Ctx, a: Anatomy)
	local red, roof, ghost = hex("C83635"), hex("352456"), hex("9BFFF1")
	a.body, a.bodySize = T(0, 0.89, 0), size(2.45, 1.21, 1.86)
	box(ctx, "Body", roof, a.body, a.bodySize)
	a.head, a.headSize = a.body, a.bodySize
	ctx.flags.eyeStyle = "glow"
	gaze(ctx, a, 0.61, 0.025, 0.41, nil, gilt)
	box(ctx, "Mouth", red, T(0, 0.65, 0.96), size(1.13, 0.115, 0.18), "mark")
	box(ctx, "Sill", red, T(0, 1.46, 0), size(2.87, 0.2, 2.15))
	pair(function(s)
		for _, f in { 0.52, -0.52 } do
			box(ctx, "Leg", "b", T(s * 0.85, 0.27, f), size(0.58, 0.54, 0.58))
		end
		box(ctx, "Pillar", red, T(s * 1.06, 2.21, 0), size(0.27, 1.53, 0.44))
		box(ctx, "Socket", gilt, T(s * 1.06, 1.68, 0), size(0.43, 0.32, 0.58))
		box(ctx, "Fang", "b", T(s * 0.37, 0.49, 0.936) * R(0, 0, s * 15), size(0.15, 0.32, 0.18))
		box(ctx, "Sleeve", "b", T(s * 1.47, 1.05, 0) * R(0, 0, s * 21), size(0.52, 1.12, 1.38))
		box(ctx, "Tassel", red, T(s * 1.53, 0.56, 0) * R(0, 0, s * 21), size(0.37, 0.67, 0.79))
		box(ctx, "Cord", gilt, T(s * 1.58, 2.61, 0.89), size(0.08, 0.78, 0.08))
		box(ctx, "Wisp", ghost, T(s * 1.58, 2.12, 0.89) * R(0, 0, 45), size(0.31, 0.31, 0.32), "neon")
		box(ctx, "Eave", red, T(s * 1.61, 3.1, 0) * R(0, 0, s * 32), size(0.56, 0.21, 2.33))
	end)
	box(ctx, "Roof", roof, T(0, 3, 0), size(3.53, 0.23, 2.35))
	box(ctx, "RoofMid", red, T(0, 3.18, 0), size(2.55, 0.22, 1.9))
	box(ctx, "RoofTop", roof, T(0, 3.36, 0), size(1.83, 0.21, 1.59))
	box(ctx, "Finial", gilt, T(0, 3.56, 0), size(0.53, 0.27, 0.57))
	box(ctx, "FinialTip", ghost, T(0, 3.98, 0) * R(0, 0, 45), size(0.61, 0.61, 0.54), "neon")
	if ctx.has.shrine_bell then
		box(ctx, "BellLoop", red, T(0, 2.81, 0), size(0.24, 0.39, 0.23))
		box(ctx, "Bell", gilt, T(0, 2.39, 0), size(0.91, 0.67, 0.82))
		box(ctx, "BellSkirt", "s", T(0, 2.12, 0), size(1.28, 0.31, 1.14))
		box(ctx, "BellLip", light, T(0, 1.99, 0), size(1.56, 0.15, 1.26), "neon")
		box(ctx, "Clapper", red, T(0, 1.86, 0), size(0.34, 0.29, 0.33))
		box(ctx, "Seal", red, T(0, 2.46, 0) * R(0, 0, 45), size(0.25, 0.25, 0.92), "mark")
	end
end

return plans
