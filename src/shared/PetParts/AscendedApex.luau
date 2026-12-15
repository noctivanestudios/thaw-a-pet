--!strict
-- Final forms for the two highest tiers. Replace individual ornaments with
-- new anatomy, preserving the hinge points that PetRig animates.
local Kit = require(script.Parent.Kit)
type Ctx = Kit.Ctx
type Paint = Kit.Paint
local T, V, R = Kit.T, Kit.V, Kit.R
local box, seg, pair = Kit.box, Kit.seg, Kit.pair
local size = Vector3.new
local forms: { [string]: (Ctx) -> () } = {}

-- Retire the entire numbered family (or just an exact numbered part).
-- Keep the other records in order, including the body and the eye stack.
local function retire(ctx: Ctx, names: string)
	local remove: { [string]: boolean } = {}
	for name in string.gmatch(names, "%S+") do
		remove[name] = true
	end
	for i = #ctx.recs, 1, -1 do
		local p = ctx.recs[i].part
		local stem = string.match(p.Name, "^%a+") or p.Name
		if remove[p.Name] or remove[stem] then
			table.remove(ctx.recs, i)
			p:Destroy()
		end
	end
end

-- The straight edge extends from a socket to a point. Signed width
-- determines which side carries the bevel, mirrored about the animal.
local function blade(
	ctx: Ctx,
	name: string,
	c: Paint,
	s: number,
	a: Vector3,
	b: Vector3,
	width: number,
	depth: number,
	finish: Kit.Finish
): BasePart
	local d = (b - a).Unit
	local up = Vector3.new(-s * d.Y, s * d.X, 0).Unit
	local plane = CFrame.fromMatrix(a, d, up, d:Cross(up))
	return Kit.wingTri(ctx, name, c, plane, 0, 0, (b - a).Magnitude, width, depth, finish)
end

-- The pupil is eclipsed by an arch of red-tipped pinions. Each lobe
-- closes to a point on the outer edge of the moving membrane.
function forms.veiled_eye(ctx: Ctx)
	retire(ctx, "Seal WingArm WingFinger WingClaw WingVein Thorn")
	local garnet = Color3.fromHex("#9C204B")
	local night = Color3.fromHex("#21172E")
	pair(function(s: number)
		local function v(x: number, y: number, f: number)
			return V(s * x, y, f)
		end
		local group = Kit.wingGroup(s)
		local root = ctx.rigs[group]
		local elbow = v(2.48, 3.96, -0.79)
		local crest = v(0.39, 5.13, -1.13)
		local peak = v(1.33, 4.82, -1)
		local parts = {
			seg(ctx, "WingArm", night, root, elbow, 0.53),
			seg(ctx, "WingArm", "s", elbow, peak, 0.39),
			seg(ctx, "WingArm", garnet, peak, crest, 0.276, "shiny"),
			blade(ctx, "WingClaw", "a", s, peak, v(0.64, 5.96, -1.07), 0.44, 0.315, "neon"),
			blade(ctx, "WingFinger", night, s, v(2.33, 3.98, -0.8), v(4.45, 4.36, -1.34), -0.81, 0.397, nil),
			blade(ctx, "WingFinger", "s", s, v(1.99, 3.35, -0.645), v(5.491, 2.083, -1.08), -0.852, 0.341, nil),
			blade(ctx, "WingFinger", night, s, v(1.51, 2.81, -0.48), v(3.28, 0.46, -0.8), -0.61, 0.322, nil),
			blade(ctx, "WingClaw", garnet, s, v(1.88, 4.38, -0.9), v(1.26, 3.04, -0.954), -0.49, 0.268, nil),
		}
		Kit.join(group, parts)
		blade(ctx, "Spire", "s", s, v(0.54, 2.74, -0.04), v(0.27, 4.41, -0.21), -0.39, 0.39, nil)
		blade(ctx, "Cinder", "a", s, v(0.67, 2.92, 0.105), v(0.56, 3.82, -0.04), -0.172, 0.147, "neon")
	end)
end

-- Four staggered pairs of flight vanes unfold in the same wing plane.
-- Their roots sit on separate levels of the breast.
function forms.seraph_owl(ctx: Ctx)
	retire(ctx, "Wing Feather")
	for _, s in { -1, 1 } do
		local group = Kit.wingGroup(s)
		local hinge = ctx.rigs[group]
		-- Spread the top pair outward so height-scaled breathing keeps
		-- the feet within the exhibit clearance.
		for i, angle in { 50, 35, 18, 1 } do
			local frame = Kit.wingFrame(hinge + V(0, 1.02 - i * 0.51, 0), s, Kit.spread(angle, 24), V(0, -1, 0))
			local span = ({ 3.82, 4.434, 4.344, 3.318 })[i]
			local base = span * 0.47
			local w = if i == 4 then 0.32 else 0.434
			Kit.join(group, {
				Kit.wingBox(
					ctx,
					"Wing",
					if i % 2 == 0 then "a" else "b",
					frame,
					if i == 1 then 0.12 else -0.15,
					base,
					-w,
					0,
					0.32
				),
				Kit.wingTri(
					ctx,
					"Feather",
					if i % 2 == 0 then "b" else "a",
					frame,
					base,
					0,
					span - base,
					-w,
					0.288,
					"shiny"
				),
				Kit.wingTri(ctx, "Plume", Kit.C.gold, frame, base, -w, -base * 0.69, -0.34, 0.243, "shiny"),
			})
		end
	end
end

-- The wing cases split to reveal a double set of solar sails.
function forms.auric_scarab(ctx: Ctx)
	retire(ctx, "Wing ShellCore Keel")
	for _, s in { -1, 1 } do
		local group = Kit.wingGroup(s)
		-- Seat the inner face of the gold vane on the hinge. The lower
		-- panel starts farther along its spar to clear the abdomen on descent.
		local f = Kit.wingFrame(ctx.rigs[group], s, Kit.spread(52, 26), V(0, -1, -0.4)) * CFrame.new(0, 0, -s * 0.128)
		local g = Kit.wingFrame(ctx.rigs[group] - V(0, 0.335, 0), s, Kit.spread(24, 11), V(0, -1, -0.58))
		Kit.join(group, {
			Kit.wingBox(ctx, "Wing", "a", f, 0.032, 2.29, -0.27, 0, 0.256, "shiny"),
			Kit.wingTri(ctx, "Wing", "s", f, 2.28, -0.27, -2.22, -1.028, 0.185, "shiny"),
			Kit.wingTri(ctx, "Wing", "a", f, 2.29, 0, 1.493, -1.297, 0.211, "shiny"),
			Kit.wingBox(ctx, "Wing", "b", g, 0.118, 1.96, -0.4, 0, 0.227),
			Kit.wingTri(ctx, "Wing", "s", g, 1.96, 0, 1.737, -0.392, 0.19, "neon"),
		})
	end
end

-- The astrolabe opens into a long forked constellation train.
function forms.astrolabe_crane(ctx: Ctx)
	retire(ctx, "Arc")
	pair(function(s: number)
		local a, b, c = V(0, 1.38, -0.86), V(s * 1.62, 1.03, -2.42), V(s * 2.65, 1.64, -3.55)
		seg(ctx, "Train", "s", a, b, 0.44)
		seg(ctx, "Train", "b", b, c, 0.357)
		box(ctx, "Planet", "a", CFrame.new(c) * R(0, 0, 45), size(0.6, 0.6, 0.36), "neon")
		blade(ctx, "Stream", "a", s, V(0, 3.91, -0.8), V(s * 1.92, 4.93, -1.88), -0.447, 0.29, "shiny")
	end)
end

-- A mantle of aurora curtains cascades down behind the bell.
function forms.aurora_jelly(ctx: Ctx)
	retire(ctx, "Pendant Cheek Frill")
	pair(function(s: number)
		local function v(x: number, y: number, f: number)
			return V(s * x, y, f)
		end
		local a, b, c = v(0.95, 2.69, -0.47), v(2.012, 3.65, -0.83), v(2.72, 2.58, -0.69)
		seg(ctx, "Ruffle", "s", a, b, 0.345, "shiny")
		blade(ctx, "Ruffle", "a", s, b, c, -0.743, 0.412, "shiny")
		blade(ctx, "Curtain", "b", s, v(1.82, 3.4, -0.86), v(2.29, 0.265, -1.011), -0.699, 0.41, nil)
		blade(ctx, "Curtain", "s", s, v(1.66, 3.08, -0.606), v(2.214, 0.83, -0.715), -0.274, 0.24, "neon")
		blade(ctx, "Crest", "a", s, v(1.042, 2.82, -0.338), v(1.59, 4.61, -0.79), -0.384, 0.317, "shiny")
	end)
end

-- A second crescent rises behind the chimes, its narrow ends tipped in gold.
function forms.chime_hare(ctx: Ctx)
	retire(ctx, "Cheek Rune TailCore Bib")
	pair(function(s: number)
		local a, b, c = V(s * 0.39, 0.68, -0.638), V(s * 1.94, 1.09, -1.31), V(s * 2.99, 2.72, -1.46)
		seg(ctx, "Moon", "a", a, b, 0.54, "shiny")
		seg(ctx, "Moon", "b", b, c, 0.466)
		blade(ctx, "MoonTip", "a", s, V(2.79 * s, 2.417, -1.44), V(s * 2.29, 4.56, -1.462), -0.55, 0.41, "shiny")
	end)
end

-- The hydra grows a high dorsal frill spanning the three necks.
function forms.grotto_hydra(ctx: Ctx)
	retire(ctx, "Belly Horn Throat")
	pair(function(s: number)
		local a = V(s * 0.41, 1.49, -0.62)
		blade(ctx, "Hood", "s", s, a, V(s * 1.834, 5.939, -0.79), -1.383, 0.48, nil)
		blade(ctx, "Hood", "b", s, V(s * 0.6, 1.01, -0.88), V(s * 4.076, 4.462, -1.39), 1.235, 0.513, nil)
		blade(ctx, "Diadem", "a", s, V(s * 0.44, 4.043, 1.12), V(s * 0.77, 5.47, 0.57), -0.37, 0.32, "shiny")
		blade(ctx, "Fang", "a", s, V(s * 2.217, 2.17, 0.82), V(s * 3.22, 1.31, 0.93), -0.44, 0.33, "shiny")
	end)
end

-- A polar dragon emerges from the broken ice, with long swept foreclaws.
function forms.pale_crown_wyrm(ctx: Ctx)
	retire(ctx, "Belly Nostril Rime")
	pair(function(s: number)
		local elbow = V(s * 1.62, 1.21, 0.87)
		local wrist = V(s * 2.37, 1.66, 2.36)
		seg(ctx, "Talus", "b", V(s * 0.29, 1.94, 1.21), elbow, 0.62)
		seg(ctx, "Bracer", "a", elbow, wrist, 0.55, "shiny")
		for _, dx in { -0.2, 0.206 } do
			blade(ctx, "Talon", "s", s, wrist + V(s * dx, 0.1, 0), V(s * (2.61 + dx), 0.805, 3.11), -0.24, 0.217, nil)
		end
		blade(ctx, "Glacier", "s", s, V(s * 0.32, 2.68, 1.2), V(s * 3, 4.35, -1.17), -0.732, 0.571, "shiny")
	end)
end

-- The polar veil splits into a sweeping rear fan rising from the tail.
function forms.aurora_leviathan(ctx: Ctx)
	retire(ctx, "Belly Fluke AuroraFin")
	pair(function(s: number)
		local tail = V(s * 0.092, 2.08, -2.87)
		blade(ctx, "Stream", "a", s, tail, V(s * 0.93, 5.88, -3.03), -0.597, 0.49, "shiny")
		blade(ctx, "Stream", "s", s, tail, V(s * 2.77, 5.249, -3.38), -0.78, 0.528, "shiny")
		blade(ctx, "Stream", "a", s, tail, V(s * 3.713, 3.787, -3.22), -0.735, 0.61, "neon")
		blade(ctx, "Stream", "s", s, tail, V(s * 3.87, 1.684, -2.64), -0.61, 0.41, "shiny")
		blade(ctx, "Spur", "a", s, V(s * 0.277, 1.376, 1.24), V(s * 2.72, 0.581, 0.64), 0.615, 0.37, "shiny")
	end)
end

-- The corona condenses into a pair of towering, inward-curving sickles.
function forms.eclipse_owlbear(ctx: Ctx)
	retire(ctx, "Corona Sunray")
	pair(function(s: number)
		local a, b, c = V(s * 0.91, 2.48, 0.61), V(s * 2.77, 3.12, 0.17), V(s * 3.14, 4.74, 0.034)
		seg(ctx, "Mantle", "s", a, b, 0.72)
		seg(ctx, "Mantle", "a", b, c, 0.493, "shiny")
		blade(ctx, "Crescent", "a", s, V(s * 3.162, 4.58, 0.073), V(s * 1.31, 6.329, -0.21), 0.68, 0.535, "neon")
		blade(ctx, "Mantle", "b", s, V(s * 2.37, 2.84, 0.074), V(s * 3.73, 1.344, -0.59), -0.788, 0.576, nil)
		blade(ctx, "Corona", "a", s, V(s * 1.77, 2.821, 1.17), V(s * 3.93, 4.346, 1.02), -0.428, 0.389, "shiny")
	end)
end

-- Sun-lion. Recast the striped headdress into a radial mane on the head.
function forms.sphinx_cat(ctx: Ctx)
	retire(ctx, "Stripe Drape Torque Medallion")
	pair(function(s: number)
		local root = V(s * 0.878, 3.192, 1.42)
		blade(ctx, "Mane", "a", s, root, V(s * 1.948, 4.993, 1.061), -0.77, 0.56, "shiny")
		blade(ctx, "Mane", "s", s, V(s * 0.95, 3.292, 1.653), V(s * 2.736, 3.804, 1.766), -0.682, 0.49, nil)
		blade(ctx, "Mane", "a", s, V(s * 0.913, 2.925, 1.63), V(s * 2.417, 2.372, 1.872), -0.631, 0.519, "shiny")
		blade(ctx, "Mane", "s", s, V(s * 0.969, 2.502, 1.527), V(s * 1.62, 0.983, 1.423), -0.55, 0.429, nil)
	end)
end

-- A torch-bright ruff sweeps down the shoulders, branching like a flame.
function forms.dawnmane_qilin(ctx: Ctx)
	retire(ctx, "Mane Ear Scale")
	pair(function(s: number)
		local root = V(s * 0.457, 2.85, 1.213)
		blade(ctx, "Blaze", "s", s, root, V(s * 3.036, 4.703, -0.015), -0.957, 0.671, nil)
		blade(ctx, "Blaze", "a", s, V(s * 0.49, 2.69, 1.112), V(s * 2.94, 2.018, 0.246), 0.85, 0.613, "shiny")
		blade(ctx, "Blaze", Kit.C.gold, s, V(s * 0.51, 2.587, 1.466), V(s * 2.599, 3.46, 1.063), -0.446, 0.412, "neon")
	end)
	box(ctx, "Heart", "a", T(0, 2.491, 1.689) * R(0, 0, 45), size(0.615, 0.615, 0.335), "shiny")
end

-- New twin spires flank the sanctuary; the old corner teeth become roofs.
function forms.templeback(ctx: Ctx)
	retire(ctx, "Cap Bastion Shield")
	pair(function(s: number)
		local x = s * 1.752
		seg(ctx, "Arcade", "s", V(s * 0.891, 1.135, 0.011), V(x, 2.386, -0.094), 0.793)
		box(ctx, "Tower", "b", T(x, 3.01, -0.094), size(0.721, 1.53, 1.31))
		box(ctx, "Eave", "a", T(x, 3.727, -0.094), size(1.443, 0.237, 1.618), "shiny")
		box(ctx, "Lantern", "s", T(x, 4.006, -0.094) * R(0, 0, 45), size(0.616, 0.616, 0.63), "neon")
		blade(ctx, "Banner", "a", s, V(x, 3.575, -0.184), V(s * 3.195, 1.151, -0.575), -0.551, 0.442, "shiny")
	end)
end

-- Luminous gill fans and lifted ventral streamers frame the hanging lights.
function forms.lanternwhale(ctx: Ctx)
	retire(ctx, "Gill Stripe Belly2")
	pair(function(s: number)
		local root = V(s * 0.958, 1.69, 0.96)
		blade(ctx, "Fan", "s", s, root, V(s * 1.638, 3.918, 0.124), -0.73, 0.61, nil)
		blade(ctx, "Fan", "b", s, V(s * 0.913, 1.415, 1.016), V(s * 3.24, 3.22, 0.106), -0.712, 0.59, nil)
		blade(ctx, "Ray", "a", s, V(s * 0.944, 1.471, 1.233), V(s * 2.744, 2.163, 1.023), -0.387, 0.319, "neon")
		blade(ctx, "Skirt", "s", s, V(s * 0.78, 0.866, 0.143), V(s * 2.979, 0.211, -0.523), 0.373, 0.338, "shiny")
	end)
end

-- Two high curling cephalic lobes draw the arc of the young moon.
function forms.moonveil_ray(ctx: Ctx)
	retire(ctx, "Spot Lobe Pearl")
	pair(function(s: number)
		local a, b, c = V(s * 0.603, 0.914, 1.063), V(s * 1.186, 1.203, 1.536), V(s * 1.285, 2.236, 1.717)
		seg(ctx, "Horn", "s", a, b, 0.316)
		seg(ctx, "Horn", "b", b, c, 0.338)
		blade(ctx, "Crescent", "s", s, c, V(s * 0.322, 2.929, 1.61), 0.446, 0.357, "shiny")
		box(ctx, "Pearl", "a", CFrame.new(c) * R(0, 0, 45), size(0.453, 0.453, 0.46), "neon")
	end)
end

-- Lightning branches from the spiral horns in a zigzag all its own.
function forms.thunder_ibex(ctx: Ctx)
	retire(ctx, "Bolt")
	pair(function(s: number)
		local a, b, c = V(s * 2.86, 4.82, 0.774), V(s * 3.902, 5.92, 0.39), V(s * 3.272, 5.865, 0.133)
		seg(ctx, "Flash", "a", a, b, 0.357, "neon")
		seg(ctx, "Flash", "s", b, c, 0.341, "shiny")
		blade(ctx, "Flash", "a", s, c, V(s * 3.965, 7.386, 0.132), -0.441, 0.261, "neon")
	end)
end

-- Flowering mantis. A fan of long orchid petals opens over the head.
function forms.sundial_mantis(ctx: Ctx)
	retire(ctx, "Floret Antenna Pollen")
	pair(function(s: number)
		local root = V(s * 0.305, 2.566, 0.651)
		blade(ctx, "Orchid", "s", s, root, V(s * 0.438, 4.781, 0.033), -0.509, 0.365, "shiny")
		blade(ctx, "Orchid", "b", s, V(s * 0.436, 2.469, 0.521), V(s * 1.841, 4.104, 0.36), -0.544, 0.416, nil)
		blade(ctx, "Orchid", "a", s, V(s * 0.439, 2.441, 0.68), V(s * 1.648, 2.961, 0.823), -0.315, 0.286, "neon")
	end)
end

-- Split branches spread a broad canopy above the shoulders.
function forms.thorn_regent(ctx: Ctx)
	retire(ctx, "Leaf Thorn Thumb")
	pair(function(s: number)
		local a, b, c = V(s * 1.61, 3.084, 0.074), V(s * 3.072, 3.713, -0.192), V(s * 3.497, 5.341, -0.438)
		seg(ctx, "Bough", "b", a, b, 0.632)
		seg(ctx, "Bough", "s", b, c, 0.445)
		blade(ctx, "Frond", "a", s, c, V(s * 0.947, 6.241, -0.305), 0.891, 0.586, "shiny")
		blade(ctx, "Frond", "s", s, V(s * 3.029, 3.733, -0.081), V(s * 4.274, 4.913, 0.461), -0.719, 0.472, nil)
	end)
end

-- The ambulatory shrine unfolds a stepped pair of gates with side bells.
function forms.wandering_bellshrine(ctx: Ctx)
	retire(ctx, "Cord Wisp Eave Socket Fang")
	pair(function(s: number)
		local a, b = V(s * 1.198, 3.192, -0.006), V(s * 2.694, 3.913, -0.222)
		seg(ctx, "Gate", "b", a, b, 0.463)
		blade(ctx, "Gate", "a", s, b, V(s * 2.068, 4.896, -0.299), 0.491, 0.617, "shiny")
		seg(ctx, "Chain", "s", b, V(s * 2.722, 2.581, -0.063), 0.104)
		box(ctx, "Chime", "a", T(s * 2.722, 2.331, -0.063), size(0.636, 0.617, 0.72), "shiny")
		box(ctx, "Lip", "s", T(s * 2.722, 2.055, -0.063), size(0.849, 0.185, 0.865), "neon")
	end)
end

return function(ctx: Ctx)
	local form = forms[ctx.speciesId]
	if form then
		form(ctx)
	end
end
