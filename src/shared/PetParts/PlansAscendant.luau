--!strict
-- Transcendent guardians. Keep the catalogue's box-and-wedge language, eye
-- highlights and rig seeds. All distances here precede the species scale.
local Kit = require(script.Parent.Kit)
local Features = require(script.Parent.Features)
type Ctx = Kit.Ctx
type Anatomy = Kit.Anatomy
local plans: { [string]: Kit.PlanFn } = {}
local T, V, R = Kit.T, Kit.V, Kit.R
local size = Vector3.new
local box, wedge, mass = Kit.box, Kit.wedge, Kit.mass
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

-- Raised, tidal S. The spine links advance strictly along Z for PetRig.
function plans.aurora_leviathan(ctx: Ctx, a: Anatomy)
	local spine = {
		V(0, 3.26, 1.95),
		V(0, 2.64, 1.58),
		V(0, 1.83, 1.46),
		V(0, 1.11, 1.04),
		V(0, 0.63, 0.27),
		V(0, 0.52, -0.65),
		V(0, 0.77, -1.48),
		V(0, 1.36, -2.13),
		V(0, 1.96, -2.61),
		V(0, 2.25, -3.19),
	}
	local girth = { 1.12, 1.14, 1.23, 1.26, 1.18, 1.05, 0.9, 0.72, 0.54 }
	for i, d in girth do
		local p, q = spine[i], spine[i + 1]
		local cf = Kit.alongY((p + q) / 2, p - q, Vector3.xAxis)
		local name = if i == 4 then "Body" elseif i == 9 then "TailTip" else "Seg"
		box(ctx, name, "b", cf, size(d, (p - q).Magnitude + d * 0.51, d))
		if i <= 4 then
			box(ctx, "Belly", "s", cf * T(-d * 0.46, 0, 0), size(d * 0.14, (p - q).Magnitude * 0.84, d * 0.68))
		end
	end
	local h = T(0, 3.31, 2.33)
	mass(ctx, "Head", "b", h, size(1.87, 1.36, 1.54))
	box(ctx, "Star", C.auroraV, h * T(0, 0.541, 0.779) * R(0, 0, 45), size(0.262, 0.262, 0.216), "neon")
	box(ctx, "Snout", "s", h * T(0, -0.365, 0.93), size(1.02, 0.47, 0.81))
	box(ctx, "Jaw", C.pearl, h * T(0, -0.591, 0.88), size(0.86, 0.22, 0.85))
	gaze(ctx, a, h * T(0, 0.15, 0.77), 0.524, 0.466, 11, ctx.pal.b)
	Kit.pair(function(s: number)
		box(ctx, "Brow", C.auroraG, h * T(s * 0.498, 0.532, 0.677) * R(0, 0, s * 22), size(0.91, 0.155, 0.321), "shiny")
		if ctx.has.horns_straight then
			Kit.spikeAt(
				ctx,
				"Horn",
				"a",
				h * V(s * 0.54, 0.59, -0.18),
				V(s * 0.32, 0.68, -0.87).Unit,
				h,
				1.31,
				0.326,
				"neon"
			)
		end
		-- Two swept fins above the gills and a second pair of streamers
		-- trailing from the shoulders, with a split fan at the tail.
		local cheek = h * T(s * 0.78, 0.04, -0.16) * R(-32, -s * 18, -s * 53)
		quill(ctx, "Frill", C.auroraC, cheek, s, 1.18, 0.57, 0.34, "neon")
		local root = T(s * 0.42, 1.69, 1.27)
		quill(ctx, "Fin", "s", root * R(-16, -s * 13, -s * 43), s, 2.15, 0.84, 0.51, "shiny")
		quill(ctx, "Veil", C.auroraV, root * R(-39, -s * 18, -s * 67), s, 1.87, 0.72, 0.35, "neon")
		quill(ctx, "Fluke", C.auroraG, T(s * 0.1, 2.23, -3.211) * R(-46, 0, -s * 48), s, 1.36, 0.52, 0.32, "neon")
	end)
	if ctx.has.aurora_fins then
		local waves = { V(-0.38, 1.53, -1.21), V(-0.69, 1.15, -0.79), V(0.34, 0.64, -0.57), V(0.43, 1.62, -0.27) }
		local roots = { V(0, 1.98, 0.98), V(0, 1.22, 0.48), V(0, 0.92, -0.73), V(0, 1.55, -2.28) }
		local hues = { C.auroraG, C.auroraC, C.auroraV, C.auroraC }
		for i, p in roots do
			local fin = Kit.spikeAt(
				ctx,
				"AuroraFin",
				hues[i],
				p,
				waves[i].Unit,
				CFrame.identity,
				waves[i].Magnitude,
				0.41,
				"neon"
			)
			Kit.oneSided("winding_body", { fin })
		end
	end
end

-- The two scouts lean out of the shoulders and look in opposite
-- directions. The crowned head looks over them from a much taller neck.
function plans.grotto_hydra(ctx: Ctx, a: Anatomy)
	mass(ctx, "Body", "b", T(0, 1.26, -0.28), size(2.64, 1.81, 2.66))
	box(ctx, "Sunstone", "a", T(0, 1.456, 1.174) * R(0, 0, 45), size(0.666, 0.666, 0.26), "neon")
	box(ctx, "Belly", "s", T(0, 1.23, 0.86), size(1.69, 1.21, 0.62))
	for _, s in { -1, 1 } do
		for _, f in { -1.05, 0.67 } do
			box(ctx, "Leg", "b", T(s * 1.07, 0.564, f), size(0.883, 1.128, 0.912))
		end
	end
	local tail = { V(0, 1.32, -1.39), V(0, 0.81, -2.08), V(0, 1.17, -2.78), V(0, 1.87, -2.82) }
	Kit.chain(ctx, "Tail", "b", tail, 0.78, 0.4)
	Kit.seg(ctx, "Neck", "b", V(0, 1.77, 0.44), V(0, 3.68, 0.857), 0.86)
	Kit.seg(ctx, "Throat", "s", V(0, 1.89, 0.81), V(0, 3.58, 1.191), 0.533, nil, nil, 0.29)
	local function dragon(h: CFrame, k: number)
		box(ctx, "Head", "s", h, size(1.51, 1.082, 1.32) * k)
		box(ctx, "Snout", "b", h * T(0, -0.308 * k, 0.781 * k), size(0.896, 0.421, 0.79) * k)
		gaze(ctx, a, h * T(0, 0.17 * k, 0.66 * k), 0.43 * k, 0.477 * k, 22, ctx.pal.s)
		for _, s in { -1, 1 } do
			quill(
				ctx,
				"Horn",
				"a",
				h * T(s * 0.493 * k, 0.39 * k, -0.22 * k) * R(-24, 0, -s * 20),
				s,
				0.752 * k,
				0.353 * k,
				0.47 * k,
				"shiny"
			)
		end
	end
	local high = T(0, 3.73, 1.266)
	dragon(high, 1)
	box(ctx, "Crown", "a", high * T(0, 0.661, 0.38) * R(0, 0, 45), size(0.444, 0.444, 0.418), "neon")
	if ctx.has.multi_heads then
		for _, s in { -1, 1 } do
			Kit.seg(ctx, "Neck", "b", V(s * 0.74, 1.57, 0.106), V(s * 1.92, 2.39, 0.248), 0.713)
			dragon(T(s * 2.076, 2.532, 0.673) * R(0, -s * 24, 0), 0.876)
		end
	end
end

-- A fan of three wings on each shoulder. Each tapered feather has its
-- own edge. The gaps between tips remain open when the fan is raised.
function plans.seraph_owl(ctx: Ctx, a: Anatomy)
	mass(ctx, "Body", "b", T(0, 1.54, 0), size(1.82, 2.49, 1.63))
	local h = T(0, 2.918, 0.32)
	mass(ctx, "Head", "s", h, size(2.194, 1.721, 1.737))
	if ctx.has.heart_face then
		Kit.pair(function(s: number)
			box(ctx, "FaceDisc", C.star, h * T(s * 0.53, -0.041, 0.823) * R(0, 0, s * 10), size(0.929, 1.109, 0.218))
		end)
	end
	gaze(ctx, a, h * T(0, 0.012, 0.932), 0.518, 0.747, 10, ctx.pal.s)
	wedge(ctx, "Beak", "a", h * T(0, -0.395, 1.002) * R(-19, 0, 0), size(0.353, 0.51, 0.54), "shiny")
	box(ctx, "Medallion", "a", T(0, 1.632, 0.821) * R(0, 0, 45), size(0.498, 0.498, 0.234), "shiny")
	Kit.pair(function(s: number)
		box(ctx, "Foot", "a", T(s * 0.447, 0.249, 0.354), size(0.416, 0.498, 0.758))
		box(ctx, "Brow", "a", h * T(s * 0.596, 0.528, 0.894) * R(0, 0, s * 10), size(1.154, 0.18, 0.308), "shiny")
	end)
	if ctx.has.six_wings then
		local out = Kit.spread(0, 29)
		local up = Vector3.yAxis
		local shoulder = V(0.78, 1.806, -0.484)
		for _, s in { -1, 1 } do
			local parts = {}
			-- Keep the lower flight feathers clear of the talons even after the
			-- five-star fan rolls downward. The lowest part sets the exhibit pivot.
			for i, angle in { 62, 20, -6 } do
				local t = math.rad(angle)
				local along = out * math.cos(t) + up * math.sin(t)
				local hang = out * math.sin(t) - up * math.cos(t)
				local root = shoulder + up * ((2 - i) * 0.66)
				local f = Kit.wingFrame(root, s, along, hang)
				local span = if i == 1 then 2.94 elseif i == 2 then 2.735 else 2.07
				local w = if i == 3 then 0.414 else 0.658
				local bend = span * 0.48
				table.insert(parts, Kit.wingBox(ctx, "Wing", "a", f, -0.106, bend, -w, 0, 0.227, "shiny"))
				table.insert(
					parts,
					Kit.wingTri(ctx, "Feather", C.gold, f, bend, 0, span - bend, -w * 0.53, 0.17, "shiny")
				)
				table.insert(
					parts,
					Kit.wingTri(ctx, "Feather", "b", f, bend, -w * 0.53, span * 0.421, -w * 0.47, 0.149, nil)
				)
				table.insert(
					parts,
					Kit.wingTri(ctx, "Feather", C.gold, f, bend * 0.56, -w, span * 0.503, -w * 0.581, 0.133, "shiny")
				)
			end
			Kit.rig(ctx, Kit.wingGroup(s), V(s * shoulder.X, shoulder.Y, -shoulder.Z), parts)
		end
	end
end

-- A solar eclipse rising from a dark mantle. The lower arc sinks into
-- the shoulders, keeping the crown anchored while the head bobs.
function plans.eclipse_owlbear(ctx: Ctx, a: Anatomy)
	mass(ctx, "Body", "b", T(0, 1.932, -0.404), size(3.162, 2.669, 3.719))
	mass(ctx, "Thorax", "s", T(0, 2.312, 0.863), size(3.412, 2.645, 1.944))
	local h = T(0, 3.063, 1.969)
	mass(ctx, "Head", "b", h, size(2.623, 2.213, 1.984))
	Kit.pair(function(s: number)
		for _, f in { 1.01, -1.523 } do
			box(ctx, "Leg", "b", T(s * 1.041, 0.989, f), size(1.064, 1.536, 1.133))
			box(ctx, "Foot", "s", T(s * 1.159, 0.251, f + 0.181), size(1.459, 0.502, 1.417))
		end
		quill(ctx, "Shoulder", "b", T(s * 1.422, 2.211, 0.869) * R(-14, 0, -s * 29), s, 1.872, 0.911, 1.227, nil)
		quill(ctx, "Sunray", "a", T(s * 1.498, 2.574, 1.374) * R(-14, 0, -s * 44), s, 1.31, 0.374, 0.36, "shiny")
		quill(ctx, "Ear", "b", h * T(s * 0.856, 0.746, 0.489) * R(-11, 0, -s * 8), s, 0.934, 0.624, 0.68, nil)
		if ctx.has.face_disc then
			box(ctx, "FaceDisc", "s", h * T(s * 0.641, -0.128, 0.954) * R(0, 0, -s * 4), size(1.134, 1.246, 0.332))
		end
		box(ctx, "Brow", "b", h * T(s * 0.697, 0.645, 1.006) * R(0, 0, s * 19), size(1.343, 0.274, 0.506))
	end)
	if ctx.has.eclipse_ring then
		ctx.flags.eyeRim = ctx.pal.a
		ctx.flags.eyeRimFinish = "neon"
		ctx.flags.eyeRimGrow = 0.39
		local arc = {}
		for i = -4, 4 do
			local t = math.rad(28 * i)
			table.insert(arc, V(2.032 * math.sin(t), 3.317 + 2.032 * math.cos(t), 0.227))
		end
		Kit.loop(ctx, "Corona", "a", arc, 0.208, "neon", true, Vector3.zAxis)
	end
	gaze(ctx, a, h * T(0, 0.019, 1.12), 0.645, 0.681, 15, ctx.pal.s)
	wedge(ctx, "Beak", "a", h * T(0, -0.532, 1.244) * R(-22, 0, 0), size(0.602, 0.742, 0.799), "shiny")
	box(ctx, "Sunstone", "a", T(0, 1.53, 1.835) * R(0, 0, 45), size(0.639, 0.639, 0.307), "shiny")
end

-- A gate guardian at rest. Tall lapis vanes sweep along the back
-- above the long forepaws. The smaller bars echo the striped headcloth.
function plans.sphinx_cat(ctx: Ctx, a: Anatomy)
	mass(ctx, "Body", "b", T(0, 1.094, -0.474), size(2.342, 1.949, 3.618))
	mass(ctx, "Thorax", "s", T(0, 1.823, 1.019), size(1.962, 2.626, 1.474))
	box(ctx, "Torque", C.gold, T(0, 1.963, 1.175), size(2.043, 0.326, 1.376), "shiny")
	box(ctx, "Medallion", "a", T(0, 1.689, 1.825) * R(0, 0, 45), size(0.61, 0.61, 0.257), "shiny")
	local h = T(0, 3.081, 1.36)
	mass(ctx, "Head", "b", h, size(2.149, 1.734, 1.774))
	gaze(ctx, a, h * T(0, 0.126, 0.887), 0.542, 0.704, 6, ctx.pal.b)
	box(ctx, "Snout", "s", h * T(0, -0.404, 0.939), size(1.05, 0.455, 0.544))
	box(ctx, "Nose", "eye", h * T(0, -0.238, 1.191), size(0.322, 0.215, 0.249))
	Kit.seg(ctx, "Tail", "b", V(0, 0.683, -2.02), V(0, 0.387, -2.874), 0.417)
	Kit.seg(ctx, "Tail", "a", V(0, 0.387, -2.874), V(0, 0.859, -3.426), 0.362)
	if ctx.has.headdress then
		box(ctx, "Headband", "a", h * T(0, 0.795, 0.041), size(2.827, 0.342, 1.884), "shiny")
		box(ctx, "Sunstone", C.gold, h * T(0, 0.815, 0.994) * R(0, 0, 45), size(0.466, 0.466, 0.322), "neon")
	end
	for _, s in { -1, 1 } do
		box(ctx, "Leg", "b", T(s * 0.84, 0.653, -1.437), size(0.993, 1.306, 1.621))
		box(ctx, "Leg", "b", T(s * 0.641, 0.651, 1.49), size(0.883, 1.302, 1.206))
		box(ctx, "Foot", "s", T(s * 0.641, 0.361, 2.438), size(0.931, 0.722, 1.57))
		quill(ctx, "Ear", "b", h * T(s * 0.729, 0.659, -0.017) * R(-7, 0, -s * 9), s, 1.178, 0.829, 0.894, nil)
		if ctx.has.headdress then
			local cloth = h * T(s * 1.257, -0.262, 0.044) * R(0, 0, s * 11)
			box(ctx, "Drape", "a", cloth, size(0.489, 2.187, 1.496))
			for _, y in { -0.717, 0.221 } do
				box(ctx, "Stripe", C.gold, cloth * T(0, y, 0), size(0.591, 0.253, 1.594), "shiny")
			end
		end
		if ctx.has.wings_feather then
			local root = V(1.012, 1.579, 0.461)
			local f = Kit.wingFrame(root, s, V(0.434, 0.601, -0.896), V(0.3, -1, -0.34))
			local parts = {
				Kit.wingBox(ctx, "Wing", "a", f, -0.117, 1.48, -1.395, 0, 0.301, "shiny"),
				Kit.wingTri(ctx, "Feather", C.gold, f, 1.48, 0, 2.331, -0.411, 0.259, "shiny"),
				Kit.wingTri(ctx, "Feather", "a", f, 1.48, -0.411, 2.039, -0.493, 0.262, "shiny"),
				Kit.wingTri(ctx, "Feather", C.gold, f, 1.48, -0.904, 1.774, -0.491, 0.271, "shiny"),
			}
			Kit.rig(ctx, Kit.wingGroup(s), f.Position, parts)
		end
	end
end

return plans
