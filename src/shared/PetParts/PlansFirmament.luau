--!strict
-- The four Firmament guardians use native blocks and wedges. Points are in
-- recipe space: the third coordinate of T and V is positive toward the face.
local Kit = require(script.Parent.Kit)
local Features = require(script.Parent.Features)
type Ctx = Kit.Ctx
type Anatomy = Kit.Anatomy
local plans: { [string]: Kit.PlanFn } = {}
local T, V, R = Kit.T, Kit.V, Kit.R
local size = Vector3.new
local box, mass, seg, pair = Kit.box, Kit.mass, Kit.seg, Kit.pair
local hex = Color3.fromHex
local ink, ivory = hex("211C39"), hex("FFF3C1")

local function gaze(ctx: Ctx, a: Anatomy, face: CFrame, x: number, d: number, tilt: number, bg: Color3)
	ctx.flags.eyeFrameSnug = true
	pair(function(s)
		Features.eye(ctx, a, face * T(s * x, 0, 0) * R(0, 0, s * tilt), d, bg)
	end)
end

-- Pink orchid petals sit behind the folded forelimbs. The two gold points
-- on each wing form the hands of a sundial when viewed from the front.
function plans.sundial_mantis(ctx: Ctx, a: Anatomy)
	local rose, leaf = hex("DE386E"), hex("47D6AB")
	mass(ctx, "Body", "b", T(0, 1.17, -0.33), size(1.08, 0.93, 1.7))
	box(ctx, "Thorax", leaf, T(0, 1.69, 0.43) * R(-17, 0, 0), size(0.72, 1.35, 0.67))
	box(ctx, "Dial", "a", T(0, 1.59, 0.77) * R(-17, 0, 45), size(0.51, 0.51, 0.17))
	box(ctx, "DialCore", ivory, T(0, 1.6, 0.85) * R(-17, 0, 45), size(0.24, 0.24, 0.12), "neon")
	local h = T(0, 2.34, 0.69)
	mass(ctx, "Head", "s", h, size(1.43, 0.85, 0.86))
	gaze(ctx, a, h * T(0, 0.015, 0.43), 0.44, 0.36, 24, ctx.pal.s)
	box(ctx, "Mandible", "b", T(0, 2.15, 1.12) * R(0, 0, 45), size(0.23, 0.23, 0.21))
	pair(function(s)
		for _, f in { 0.06, -0.92 } do
			local knee = V(s * 1.13, 0.99, f - 0.19)
			seg(ctx, "Thigh", "b", V(s * 0.31, 1.15, f), knee, 0.21)
			seg(ctx, "Shin", leaf, knee, V(s * 1.38, 0.09, f + 0.14), 0.17)
		end
		box(ctx, "Floret", "s", T(s * 0.45, 2.65, 0.6) * R(0, 0, s * 35), size(0.36, 0.43, 0.45))
		seg(ctx, "Antenna", rose, V(s * 0.26, 2.64, 0.6), V(s * 0.62, 3.29, 0.32), 0.11)
		box(ctx, "Pollen", "a", T(s * 0.62, 3.28, 0.32) * R(0, 0, 45), size(0.22, 0.22, 0.22), "neon")
		seg(ctx, "Arm", "b", V(s * 0.23, 1.69, 0.5), V(s * 1.23, 1.19, 1.09), 0.24)
		seg(ctx, "Petal", rose, V(s * 1.18, 1.17, 1.07), V(s * 1.49, 2.39, 1.37), 0.31)
		Kit.wingTri(ctx, "Petal", "a", T(s * 1.47, 2.35, 1.4), 0, 0, -s * 0.57, -0.91, 0.21, "neon")
		-- Seat the covert's upper inside corner on the abdomen's outer step.
		local seat = V(s * 0.535, 1.505, -0.5)
		local w = Kit.wingFrame(seat, s, Kit.spread(35, 26), V(0, -1, -0.34)) * CFrame.new(0.09, -0.11, -s * 0.19 / 2)
		Kit.rig(ctx, Kit.wingGroup(s), seat, {
			Kit.wingBox(ctx, "WingCovert", rose, w, -0.09, 1.59, -0.18, 0.11, 0.19),
			Kit.wingTri(ctx, "WingFeather", "s", w, 1.56, -0.11, -1.4, -0.79, 0.11),
			Kit.wingTri(ctx, "WingTip", "a", w, 1.54, -0.12, 0.84, 0.56, 0.16, "neon"),
			Kit.wingTri(ctx, "WingClaw", "s", w, 1.15, 0.05, -0.8, 0.64, 0.1),
		})
	end)
end

-- A crescent swept forwards at both ends. The open belly and two long
-- ribbons remain visible from below when the ray is above the camera.
function plans.moonveil_ray(ctx: Ctx, a: Anatomy)
	local plum, moon = hex("6248BE"), hex("FFF2D7")
	mass(ctx, "Body", "b", T(0, 0.75, 0), size(1.77, 0.97, 2.13))
	box(ctx, "Belly", "s", T(0, 0.46, 0.06), size(1.53, 0.43, 2.11))
	box(ctx, "Keel", "a", T(0, 0.26, 0.08), size(0.41, 0.14, 1.63), "neon")
	local h = T(0, 0.83, 0.92)
	mass(ctx, "Head", "b", h, size(1.67, 0.96, 0.83))
	ctx.flags.eyeRim = ctx.pal.a
	ctx.flags.eyeRimGrow = 0.32
	gaze(ctx, a, h * T(0, 0.015, 0.415), 0.48, 0.325, -5, ctx.pal.b)
	box(ctx, "Moon", moon, T(0, 1.16, 1.29) * R(0, 0, 45), size(0.26, 0.26, 0.19), "neon")
	box(ctx, "Mouth", "s", T(0, 0.66, 1.35), size(0.35, 0.083, 0.1))
	seg(ctx, "Tail", plum, V(0, 0.82, -0.89), V(0, 1.06, -2.1), 0.34)
	seg(ctx, "Tail", "s", V(0, 1.07, -2), V(0, 0.55, -3.21), 0.22)
	box(ctx, "Veil", "a", T(0, 0.56, -3.19) * R(45, 0, 45), size(0.42, 0.42, 0.42), "neon")
	pair(function(s)
		seg(ctx, "Veil", plum, V(s * 0.13, 0.99, -1.71), V(s * 0.71, 0.52, -2.79), 0.19)
		seg(ctx, "Veil", "a", V(s * 0.67, 0.54, -2.73), V(s * 0.83, 0.7, -3.39), 0.14, "neon")
		seg(ctx, "Lobe", "s", V(s * 0.74, 0.75, 1.09), V(s * 0.98, 1.08, 1.77), 0.21)
		box(ctx, "Pearl", moon, T(s * 0.98, 1.08, 1.77) * R(0, 0, 45), size(0.24, 0.24, 0.24), "neon")
		box(ctx, "Spot", "a", T(s * 0.43, 1.227, 0.08) * R(0, 45, 0), size(0.29, 0.12, 0.29), "neon")
		box(ctx, "Spot", "s", T(s * 0.26, 1.224, -0.5) * R(0, 45, 0), size(0.19, 0.12, 0.19))
		local w = Kit.wingFrame(V(0.73, 0.85, 0.14), s, Kit.spread(29, -16), V(0, 0, -1))
		Kit.rig(ctx, Kit.wingGroup(s), w.Position, {
			Kit.wingBox(ctx, "WingCovert", "s", w, -0.1, 2.08, -0.19, 0.13, 0.22),
			Kit.wingTri(ctx, "Wing", "b", w, 0, -0.12, 2.06, -1.09, 0.17),
			Kit.wingTri(ctx, "Wing", plum, w, 0, 0.09, 1.53, 0.62, 0.16),
			Kit.wingTri(ctx, "WingTip", "a", w, 2.04, 0.05, -0.51, 1.14, 0.14, "neon"),
			Kit.wingTri(ctx, "WingTip", moon, w, 2.03, 0.04, 0.32, 0.94, 0.11),
		})
	end)
end

-- Four changes of direction describe each curl in the frontal plane.
-- Its tip turns back towards the viewer, exposing the dark centre.
function plans.thunder_ibex(ctx: Ctx, a: Anatomy)
	local storm, brass = hex("282343"), hex("FCBD57")
	mass(ctx, "Body", "b", T(0, 2, -0.21), size(1.91, 1.91, 2.87))
	box(ctx, "Neck", "s", T(0, 2.67, 1.04) * R(-24, 0, 0), size(1.41, 2, 1.13))
	local h = T(0, 3.41, 1.59)
	mass(ctx, "Head", "b", h, size(1.78, 1.47, 1.31))
	ctx.flags.eyeRim = ctx.pal.a
	ctx.flags.eyeRimGrow = 0.24
	gaze(ctx, a, h * T(0, 0.1, 0.655), 0.52, 0.4, 15, ctx.pal.b)
	box(ctx, "Snout", "s", T(0, 3.12, 2.39), size(0.81, 0.52, 0.61))
	box(ctx, "Nose", storm, T(0, 3.24, 2.68), size(0.46, 0.21, 0.139))
	box(ctx, "Crest", brass, T(0, 3.92, 2.19) * R(0, 0, 45), size(0.35, 0.35, 0.21))
	box(ctx, "Beard", "s", T(0, 2.69, 2.18) * R(-17, 0, 45), size(0.49, 0.49, 0.52))
	seg(ctx, "Tail", "s", V(0, 2.19, -1.52), V(0, 2.83, -2.08), 0.49)
	pair(function(s)
		for _, f in { 0.76, -1.13 } do
			box(ctx, "Leg", storm, T(s * 0.62, 0.84, f), size(0.54, 1.68, 0.55))
			box(ctx, "Foot", brass, T(s * 0.62, 0.2, f + 0.04), size(0.61, 0.4, 0.73))
		end
		seg(ctx, "Bolt", "a", V(s * 0.94, 2.62, -0.97), V(s * 0.94, 1.96, 0.09), 0.18, "neon")
		seg(ctx, "Bolt", "a", V(s * 0.94, 2.01, 0.03), V(s * 0.94, 1.95, -0.57), 0.18, "neon")
		seg(ctx, "Bolt", "a", V(s * 0.94, 1.99, -0.51), V(s * 0.94, 1.36, 0.52), 0.18, "neon")
		local curve = {
			V(s * 0.51, 3.84, 1.41),
			V(s * 1.08, 5.08, 0.88),
			V(s * 2.12, 5.21, 0.72),
			V(s * 2.6, 4.25, 0.94),
			V(s * 1.99, 3.58, 1.51),
			V(s * 1.57, 4.27, 1.88),
		}
		for i = 1, 5 do
			seg(
				ctx,
				if i == 5 then "HornTip" else "Horn",
				if i == 5 then "a" elseif i == 2 then brass else storm,
				curve[i],
				curve[i + 1],
				0.62 - 0.065 * i,
				if i == 5 then "neon" else nil
			)
		end
	end)
end

function plans.ember_cerberus(ctx: Ctx, a: Anatomy)
	local magma, ash = hex("FF591B"), hex("682743")
	mass(ctx, "Body", "b", T(0, 1.53, -0.12), size(2.82, 1.86, 2.68))
	pair(function(s)
		for _, f in { 0.72, -0.96 } do
			box(ctx, "Leg", ash, T(s * 0.98, 0.65, f), size(0.79, 1.3, 0.83))
		end
	end)
	box(ctx, "Coal", "a", T(0, 1.48, 1.22) * R(0, 0, 45), size(0.68, 0.68, 0.25), "neon")
	seg(ctx, "Tail", ash, V(0, 1.57, -1.29), V(0, 1.92, -2.16), 0.56)
	seg(ctx, "TailFlame", magma, V(0, 1.86, -2.09), V(0, 2.88, -2.6), 0.59, "neon")
	seg(ctx, "TailFlame", "a", V(0, 2.84, -2.54), V(0, 3.54, -2.48), 0.34, "neon")
	local function pup(h: CFrame, k: number)
		box(ctx, "Head", "s", h, size(1.66, 1.39, 1.32) * k)
		gaze(ctx, a, h * T(0, 0.195 * k, 0.66 * k), 0.486 * k, 0.444 * k, 19, ctx.pal.s)
		box(ctx, "Snout", ivory, h * T(0, -0.285 * k, 0.78 * k), size(0.82, 0.49, 0.57) * k)
		box(ctx, "Nose", ink, h * T(0, -0.14 * k, 1.053 * k), size(0.37, 0.25, 0.2) * k, "mark")
		pair(function(s)
			Kit.wingTri(
				ctx,
				"Ear",
				"b",
				h * T(s * 0.67 * k, 0.53 * k, 0.16 * k) * R(13, 0, -s * 12),
				0,
				0,
				-s * 0.55 * k,
				0.85 * k,
				0.45 * k
			)
		end)
	end
	seg(ctx, "Neck", ash, V(0, 2.01, 0.5), V(0, 3.27, 1.13), 1.03)
	pup(T(0, 3.31, 1.39), 1.08)
	pair(function(s)
		seg(ctx, "Neck", ash, V(s * 1, 1.71, 0.39), V(s * 1.78, 2.18, 0.83), 0.84)
		pup(T(s * 1.93, 2.21, 1.09) * R(0, -s * 16, 0), 0.91)
	end)
end

return plans
