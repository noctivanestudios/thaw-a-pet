--!strict
local Kit = require(script.Parent.Kit)
local Features = require(script.Parent.Features)
type Ctx = Kit.Ctx
type Anatomy = Kit.Anatomy
local plans: { [string]: Kit.PlanFn } = {}
local T, V, R = Kit.T, Kit.V, Kit.R
local size = Vector3.new
local C = Kit.C

-- Angle the eye and its light together. Preserve the colour and glint shape
-- chosen for that animal in PetEyes even on the two smaller hydra heads.
local function gaze(ctx: Ctx, a: Anatomy, face: CFrame, offset: number, height: number, tilt: number, bg: Color3)
	ctx.flags.eyeFrameSnug = true
	Kit.pair(function(s: number)
		Features.eye(ctx, a, face * T(s * offset, 0, 0) * R(0, 0, s * tilt), height, bg)
	end)
end

-- A pointed quill in the local frontal plane. Its long straight edge
-- emerges from the root, with the taper on the inside of the silhouette.
local function quill(
	ctx: Ctx,
	name: string,
	color: Kit.Paint,
	frame: CFrame,
	s: number,
	height: number,
	width: number,
	depth: number,
	finish: Kit.Finish
)
	Kit.wingTri(ctx, name, color, frame, s * width / 2, 0, -s * width, height, depth, finish)
end

local box, mass, seg = Kit.box, Kit.mass, Kit.seg
local midnight = Color3.fromHex("#23214A")

-- The coil doubles back across the chest but never reverses Z, so the
-- snake rig can walk the joints in order from the skull to the rattle.
function plans.pale_crown_wyrm(ctx: Ctx, a: Anatomy)
	local path = {
		V(0, 2.94, 1.37),
		V(0, 2.08, 1.18),
		V(0.29, 1.15, 0.97),
		V(1.42, 0.62, 0.75),
		V(1.77, 0.55, -0.18),
		V(0.52, 0.53, -0.62),
		V(-1.33, 0.54, -0.86),
		V(-1.87, 0.81, -1.7),
		V(-1.35, 1.33, -2.34),
		V(-0.51, 1.58, -2.82),
	}
	for i, d in { 1.21, 1.18, 1.17, 1.14, 1.08, 1, 0.91, 0.74, 0.53 } do
		local p, q = path[i], path[i + 1]
		local name = if i == 4 then "Body" elseif i == 9 then "TailTip" else "Seg"
		local link = seg(ctx, name, "b", p, q, d)
		Kit.oneSided("winding_body", { link })
		if i <= 2 then
			local band = box(ctx, "Belly", "s", link.CFrame, size(d * 1.065, 0.23, d * 1.066), "shiny")
			Kit.oneSided("winding_body", { band })
		end
		if i >= 6 then
			local blade = Kit.spikeAt(
				ctx,
				"Rime",
				"a",
				(p + q) / 2 + V(0, d * 0.31, 0),
				V(-0.23, 0.92, -0.65).Unit,
				CFrame.identity,
				0.83,
				d * 0.41,
				"shiny"
			)
			Kit.oneSided("winding_body", { blade })
		end
	end
	local h = T(0, 2.876, 1.82)
	mass(ctx, "Head", "s", h, size(2.16, 1.39, 1.68))
	box(ctx, "Jaw", "b", h * T(0, -0.59, 1.06), size(1.12, 0.29, 1.06))
	box(ctx, "Snout", "s", h * T(0, -0.368, 1.13), size(1.24, 0.36, 1.13))
	box(ctx, "Diadem", "a", h * T(0, 0.48, 0.82) * R(0, 0, 45), size(0.41, 0.41, 0.21), "neon")
	gaze(ctx, a, h * T(0, 0.12, 0.84), 0.6, 0.49, 16, ctx.pal.s)
	Kit.pair(function(s: number)
		box(ctx, "Brow", midnight, h * T(s * 0.618, 0.445, 0.854) * R(0, 0, s * 24), size(0.94, 0.163, 0.28))
		box(ctx, "Nostril", "b", h * T(s * 0.365, -0.356, 1.69), size(0.17, 0.117, 0.116))
		quill(ctx, "Fang", "s", h * T(s * 0.5, -0.49, 1.56), s, -0.413, 0.19, 0.235, nil)
		quill(ctx, "Ruff", "b", h * T(s * 0.88, 0.03, -0.23) * R(-19, 0, -s * 77), s, 1.14, 0.77, 0.49, nil)
		quill(ctx, "Ruff", "a", h * T(s * 0.88, -0.26, 0.035) * R(-24, 0, -s * 115), s, 0.96, 0.49, 0.32, "shiny")
		quill(ctx, "Icicle", "a", h * T(s * 0.417, 0.57, -0.16) * R(-18, 0, -s * 12), s, 1.29, 0.479, 0.53, "shiny")
		quill(ctx, "Icicle", "s", h * T(s * 0.82, 0.39, -0.42) * R(-29, 0, -s * 45), s, 1.29, 0.415, 0.42, "shiny")
	end)
end

-- A stepped parasol with a scalloped hem. The six ribbon ends turn
-- inwards and then back out, in two alternating lengths.
function plans.aurora_jelly(ctx: Ctx, a: Anatomy)
	mass(ctx, "Body", "b", T(0, 2.615, 0), size(2.49, 1.32, 2.14))
	box(ctx, "Rim", "s", T(0, 2.02, 0), size(2.757, 0.233, 2.32), "shiny")
	box(ctx, "Cap", "s", T(0, 3.29, 0), size(1.66, 0.284, 1.55), "shiny")
	box(ctx, "Crest", "a", T(0, 3.545, 0) * R(0, 0, 45), size(0.51, 0.51, 0.61), "neon")
	box(ctx, "Pearl", "a", T(0, 3.073, 1.065) * R(0, 0, 45), size(0.258, 0.258, 0.149), "neon")
	gaze(ctx, a, T(0, 2.596, 1.07), 0.639, 0.512, -6, ctx.pal.b)
	Kit.pair(function(s: number)
		quill(ctx, "Crest", "a", T(0.986 * s, 2.965, -0.14) * R(-12, 0, -s * 36), s, 0.797, 0.368, 0.486, "shiny")
		box(ctx, "Cheek", "a", T(s * 0.914, 2.316, 1.062), size(0.315, 0.098, 0.096), "neon")
		box(ctx, "Frill", "s", T(0.887 * s, 1.924, 0.046) * R(0, 0, 45), size(0.47, 0.47, 2.214), "shiny")
		for i, p in { V(0.392, 1.99, 0.712), V(1.068, 1.978, -0.019), V(0.475, 1.97, -0.741) } do
			local dir = V(s, 1, 1)
			local root = dir * p
			local bend = root + V(0.29 * s, -0.632, -0.17)
			local hook = bend + V(-0.343 * s, if i == 2 then -0.291 else -0.586, -0.22)
			local tip = hook + V(s * 0.243, if i == 2 then -0.381 else -0.574, 0.237)
			local color: Kit.Paint = if i == 2 then "a" elseif i == 1 then "s" else "b"
			seg(ctx, "Tentacle", color, root, bend, 0.237)
			seg(ctx, "Tentacle", color, bend, hook, 0.186)
			seg(ctx, "Tentacle", color, hook, tip, 0.149)
			box(
				ctx,
				"Pendant",
				if i == 2 then "s" else "a",
				CFrame.new(tip) * R(0, 0, 45),
				size(0.232, 0.232, 0.186),
				"neon"
			)
		end
	end)
end

-- Broad ears carry the paired temple bells. A narrow yoke puts the
-- clappers outside the cheeks, keeping them visible beside the face.
function plans.chime_hare(ctx: Ctx, a: Anatomy)
	local h = T(0, 2.112, 0.436)
	mass(ctx, "Body", "s", T(0, 0.927, -0.248), size(1.872, 1.804, 1.711))
	mass(ctx, "Head", "b", h, size(2.12, 1.654, 1.765))
	mass(ctx, "Tail", "b", T(0, 0.722, -1.343), size(0.867, 0.86, 0.823))
	box(ctx, "Bib", "b", T(0, 0.849, 0.606), size(1.055, 1.037, 0.379))
	box(ctx, "Nose", "s", h * T(0, -0.27, 0.907) * R(0, 0, 45), size(0.181, 0.181, 0.152))
	box(ctx, "Star", "a", h * T(0, 0.514, 0.886) * R(0, 0, 45), size(0.293, 0.293, 0.169), "shiny")
	gaze(ctx, a, h * T(0, -0.052, 0.8825), 0.535, 0.557, 5, ctx.pal.b)
	Kit.pair(function(s: number)
		box(ctx, "Foot", "b", T(0.789 * s, 0.288, 0.481) * R(0, -12 * s, 0), size(0.787, 0.576, 1.395))
		box(ctx, "Arm", "b", T(0.658 * s, 1.004, 0.932) * R(-14, 0, -s * 35), size(0.403, 0.667, 0.473))
		box(ctx, "Cheek", C.pink, h * T(0.754 * s, -0.405, 0.873), size(0.316, 0.115, 0.114))
		local ear = h * T(s * 0.478, 0.614, -0.151) * R(-12, 0, -s * 20)
		box(ctx, "Ear", "b", ear * T(0, 1.163, 0), size(0.713, 2.474, 0.67))
		box(ctx, "EarInner", "s", ear * T(0, 1.232, 0.332), size(0.432, 1.902, 0.123))
		quill(ctx, "Ear", "b", ear * T(0, 2.331, 0), -s, 0.343, 0.689, 0.59, nil)
		box(ctx, "Cuff", "a", ear * T(0, 0.745, 0), size(0.844, 0.254, 0.833), "shiny")
		local bell = T(s * 1.607, 2.542, 0.24)
		seg(ctx, "Yoke", "a", ear * V(s * 0.29, 0.721, 0.053), bell * V(0, 0.647, 0), 0.126, "shiny")
		box(ctx, "Cord", midnight, bell * T(0, 0.49, 0), size(0.126, 0.492, 0.126))
		box(ctx, "Chime", "a", bell, size(0.615, 0.641, 0.62), "shiny")
		box(ctx, "Lip", "a", bell * T(0, -0.3, 0), size(0.891, 0.188, 0.791), "shiny")
		box(ctx, "Clapper", "s", bell * T(0, -0.453, 0) * R(0, 0, 45), size(0.321, 0.321, 0.338), "neon")
		box(ctx, "Rune", midnight, bell * T(0, 0.026, 0.304) * R(0, 0, 45), size(0.205, 0.205, 0.096))
	end)
end

-- A gilded sun disk held between the mandibles. The stepped elytra
-- open around a second, opal-coloured carapace.
function plans.auric_scarab(ctx: Ctx, a: Anatomy)
	mass(ctx, "Body", "b", T(0, 1.023, -0.411), size(2.137, 1.441, 2.668))
	mass(ctx, "Shell", "s", T(0, 1.577, -0.587), size(1.963, 0.87, 2.49), "shiny")
	box(ctx, "Keel", "a", T(0, 1.937, -0.601), size(0.263, 0.295, 2.535), "shiny")
	local h = T(0, 1.238, 1.199)
	mass(ctx, "Head", "b", h, size(1.858, 1.317, 1.394))
	gaze(ctx, a, h * T(0, -0.04, 0.697), 0.536, 0.46, 12, ctx.pal.b)
	local disk = h * T(0, 1.237, 0.188)
	box(ctx, "Sun", "a", disk * R(0, 0, 45), size(0.793, 0.793, 0.26), "shiny")
	box(ctx, "Sun", "a", disk, size(0.841, 0.841, 0.233), "shiny")
	box(ctx, "Opal", "s", disk * T(0, 0, 0.141) * R(0, 0, 45), size(0.428, 0.428, 0.141), "neon")
	Kit.pair(function(s: number)
		for i, z in { -1.146, 0.033, 0.844 } do
			local spread = if i == 2 then 1.675 else 1.334
			local f = z + (i - 2) * 0.58
			local knee = V(spread * s, 0.718, f)
			seg(ctx, "Leg", "a", V(0.789 * s, 1.136, z), knee, 0.27, "shiny")
			seg(ctx, "Leg", "b", knee, V(s * (spread + 0.121), 0.089, f + 0.174), 0.216)
		end
		quill(
			ctx,
			"Mandible",
			"a",
			h * T(s * 0.271, -0.415, 0.631) * R(51, 0, -s * 14),
			s,
			-0.467,
			0.259,
			0.31,
			"shiny"
		)
		quill(ctx, "Horn", "a", h * T(s * 0.619, 0.495, 0.086) * R(0, 0, s * 4), s, 0.898, 0.403, 0.421, "shiny")
		if ctx.has.wings_feather then
			-- Put the gold plate's inner corner on the abdomen just outside the shell.
			-- The lower panels start outboard of it so the flap clears the abdomen.
			local seat = V(s * 1.058, 1.56, 0.22)
			local frame = Kit.wingFrame(seat, s, V(1, 0.64, -0.26), V(0, -1, -1.16)) * CFrame.new(0, 0, -s * 0.227 / 2)
			local parts = {
				Kit.wingBox(ctx, "Wing", "a", frame, 0, 1.301, -0.283, 0, 0.227, "shiny"),
				Kit.wingBox(ctx, "Wing", "s", frame, 0.057, 1.295, -1.059, -0.283, 0.194, "shiny"),
				Kit.wingTri(ctx, "Wing", "a", frame, 1.295, 0, 0.613, -1.059, 0.218, "shiny"),
				Kit.wingTri(ctx, "Wing", "b", frame, 1.295, -1.059, -1.212, -0.591, 0.179, "shiny"),
			}
			Kit.rig(ctx, Kit.wingGroup(s), seat, parts)
		end
	end)
end

return plans
