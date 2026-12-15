--!strict
-- Celestial silhouettes in pet space. The shoulder hinges and named tail,
-- tusk and ear parts are also the anchors used by the motion and final forms.
local Kit = require(script.Parent.Kit)
local Features = require(script.Parent.Features)
type Ctx = Kit.Ctx
type Anatomy = Kit.Anatomy
local plans: { [string]: Kit.PlanFn } = {}
local T, V, R = Kit.T, Kit.V, Kit.R
local box, mass, seg, pair = Kit.box, Kit.mass, Kit.seg, Kit.pair
local size = Vector3.new
local hex = Color3.fromHex

local function eyes(ctx: Ctx, a: Anatomy, x: number, y: number, d: number, tilt: number)
	a.eyeMode = "fixed"
	a.eyeScale = d / (0.32 * math.min(a.headSize.X, a.headSize.Y))
	ctx.flags.eyeFrameSnug = true
	pair(function(s)
		table.insert(a.eyePos, a.head * T(s * x, y, a.headSize.Z / 2) * R(0, 0, s * tilt))
	end)
	Features.eyes(ctx, a)
end

local coal, ruby, flame, sun, core = hex("551638"), hex("C61935"), hex("FF521F"), hex("FFB31D"), hex("FFF59B")

-- The longest primaries rise above the brow. Sawtooth edges and a dark
-- leading edge make the wings legible against snow even without bloom.
local function solarWings(ctx: Ctx)
	pair(function(s)
		local frame = Kit.wingFrame(V(0.49, 1.74, -0.13), s, Kit.spread(43, 15), V(0, -1, -0.49))
		local parts = {
			Kit.wingBox(ctx, "WingCovert", ruby, frame, -0.17, 2.49, -0.54, 0.05, 0.24),
			Kit.wingTri(ctx, "WingTip", sun, frame, 2.42, -0.47, 0.69, 0.84, 0.15, "neon"),
			Kit.wingTri(ctx, "WingFeather", flame, frame, 0.82, -0.48, -0.59, -1.11, 0.11),
			Kit.wingTri(ctx, "WingFeather", sun, frame, 1.37, -0.48, -0.55, -1.28, 0.11, "neon"),
			Kit.wingTri(ctx, "WingFeather", flame, frame, 1.90, -0.48, -0.53, -1.31, 0.11),
			Kit.wingTri(ctx, "WingFeather", sun, frame, 2.42, -0.48, -0.52, -1.11, 0.11, "neon"),
			Kit.wingTri(ctx, "WingClaw", core, frame, 1.94, 0.02, -0.76, 0.51, 0.12, "neon"),
		}
		Kit.rig(ctx, Kit.wingGroup(s), frame.Position, parts)
	end)
end

function plans.solar_phoenix(ctx: Ctx, a: Anatomy)
	a.body, a.bodySize = T(0, 1.29, 0), size(1.27, 1.54, 1.51)
	mass(ctx, "Body", ruby, a.body, a.bodySize)
	box(ctx, "Belly", sun, T(0, 1.29, 0.73) * R(0, 0, 45), size(0.82, 0.82, 0.23))
	box(ctx, "Heart", core, T(0, 1.36, 0.84) * R(0, 0, 45), size(0.43, 0.43, 0.19), "neon")
	pair(function(s)
		box(ctx, "Leg", coal, T(s * 0.36, 0.4, -0.03), size(0.26, 0.8, 0.28))
		box(ctx, "Foot", sun, T(s * 0.36, 0.13, 0.12), size(0.47, 0.26, 0.68))
	end)
	a.head, a.headSize = T(0, 2.34, 0.57), size(1.54, 1.19, 1.23)
	mass(ctx, "Head", flame, a.head, a.headSize)
	ctx.flags.eyeBg = flame
	eyes(ctx, a, 0.42, 0.02, 0.36, 16)
	box(ctx, "Beak", sun, T(0, 2.2, 1.31) * R(-13, 0, 0), size(0.41, 0.28, 0.48))
	Kit.wedge(ctx, "BeakLow", coal, T(0, 2.04, 1.46) * R(180, 0, 0), size(0.28, 0.29, 0.26))
	pair(function(s)
		box(ctx, "Brow", coal, T(s * 0.45, 2.61, 1.2) * R(0, 0, s * 23), size(0.69, 0.15, 0.18), "mark")
	end)
	if ctx.has.flame_crest then
		seg(ctx, "Flame", core, V(0, 2.75, 0.85), V(0, 3.76, 0.02), 0.34, "neon")
		pair(function(s)
			seg(ctx, "Flame", sun, V(s * 0.4, 2.69, 0.63), V(s * 0.71, 3.38, 0.37), 0.34)
		end)
	end
	seg(ctx, "Tail", ruby, V(0, 1.26, -0.62), V(0, 1.06, -1.7), 0.57)
	seg(ctx, "TailFlame", flame, V(0, 1.06, -1.57), V(0, 1.44, -2.64), 0.59)
	seg(ctx, "TailFlame", core, V(0, 1.39, -2.53), V(0, 2.09, -3.15), 0.26, "neon")
	pair(function(s)
		seg(ctx, "TailFeather", sun, V(s * 0.19, 1.02, -1.69), V(s * 1.02, 1.74, -2.84), 0.31, "neon")
	end)
	if ctx.has.wings_feather then
		solarWings(ctx)
	end
end

local night, wool, plum, star, frost = hex("241D46"), hex("534482"), hex("9665A0"), hex("79FFFC"), hex("FFEBBC")

function plans.star_mammoth(ctx: Ctx, a: Anatomy)
	a.body, a.bodySize = T(0, 2.36, -0.61), size(3.37, 2.92, 3.86)
	mass(ctx, "Body", wool, a.body, a.bodySize)
	box(ctx, "Tail", plum, T(0, 1.93, -2.48) * R(-20, 0, 0), size(0.39, 1.32, 0.4))
	box(ctx, "Hump", night, T(0, 3.67, -0.18) * R(12, 0, 0), size(2.95, 1.03, 2.96))
	pair(function(s)
		for _, f in { 0.54, -1.86 } do
			box(ctx, "Leg", night, T(s * 1.08, 0.78, f), size(1.09, 1.56, 1.19))
		end
		if ctx.has.shaggy_skirt then
			for _, f in { 0.22, -1.33 } do
				box(ctx, "Shag", wool, T(s * 1.6, 1.64, f) * R(45, 0, 0), size(0.41, 1.36, 1.36))
			end
		end
		if ctx.has.star_spots then
			seg(ctx, "StarLine", star, V(s * 1.67, 2.65, -0.19), V(s * 1.67, 3.11, -1.88), 0.1, "neon")
			for i, f in { -0.19, -1.03, -1.88 } do
				local d = if i == 2 then 0.47 else 0.26
				box(
					ctx,
					"Star",
					if i == 2 then frost else star,
					T(s * 1.7, 2.65 + (i - 1) * 0.23, f) * R(45, 0, 0),
					size(0.21, d, d),
					"neon"
				)
			end
		end
	end)
	a.head, a.headSize = T(0, 3.04, 1.62), size(2.89, 2.54, 1.89)
	mass(ctx, "Head", night, a.head, a.headSize)
	ctx.flags.eyeRim = star
	ctx.flags.eyeRimGrow = 0.3
	eyes(ctx, a, 0.81, 0.1, 0.55, 8)
	box(ctx, "Forelock", plum, T(0, 4.08, 2.4) * R(0, 0, 45), size(1.03, 1.03, 0.51))
	seg(ctx, "Snout", wool, V(0, 2.96, 2.47), V(0, 1.24, 3.02), 0.78)
	seg(ctx, "Snout", wool, V(0, 1.28, 2.98), V(0, 0.96, 3.72), 0.61)
	seg(ctx, "Nose", plum, V(0, 0.91, 3.61), V(0, 1.31, 4.06), 0.55)
	pair(function(s)
		box(ctx, "Ear", plum, T(s * 1.62, 3.19, 1.54) * R(0, s * 22, -s * 19), size(1.13, 1.91, 0.53))
		if ctx.has.tusks_curved then
			seg(ctx, "Tusk", frost, V(s * 0.91, 2.38, 2.42), V(s * 1.6, 1.86, 3.25), 0.56)
			seg(ctx, "Tusk", frost, V(s * 1.53, 1.86, 3.23), V(s * 2.65, 2.38, 3.84), 0.45)
			seg(ctx, "Tusk", star, V(s * 2.63, 2.32, 3.81), V(s * 2.32, 3.92, 3.34), 0.32, "neon")
		end
	end)
end
return plans
