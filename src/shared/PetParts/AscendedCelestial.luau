--!strict
-- The final silhouettes use the sockets and paint of each original animal.
-- Recutting a part updates the primitive record too, for accurate exhibit bounds.
local Kit = require(script.Parent.Kit)
type Ctx = Kit.Ctx
local T, V, R, C = Kit.T, Kit.V, Kit.R, Kit.C
local size = Vector3.new
local forms: { [string]: (Ctx) -> () } = {}

local function get(ctx: Ctx, name: string): BasePart
	return ctx.model:FindFirstChild(name) :: BasePart
end

local function fit(ctx: Ctx, name: string, frame: CFrame, dimensions: Vector3, wedge: boolean?)
	local p = get(ctx, name)
	p.Size = dimensions
	p.CFrame = frame
	if wedge ~= nil then
		(p :: Part).Shape = if wedge then Enum.PartType.Wedge else Enum.PartType.Block
		for _, rec in ctx.recs do
			if rec.part == p then
				rec.shape = if wedge then "wedge" else "block"
				break
			end
		end
	end
end

-- A quill tapers from a broad socket to a single tip. The hint points to its leading edge.
local function quill(ctx: Ctx, name: string, root: Vector3, tip: Vector3, width: number, depth: number, hint: Vector3?)
	local back = (root - tip).Unit
	local d = hint or Vector3.yAxis
	local up = (d - back * d:Dot(back)).Unit
	fit(
		ctx,
		name,
		CFrame.fromMatrix((root + tip + up * width) / 2, up:Cross(back), up, back),
		size(depth, width, (root - tip).Magnitude),
		true
	)
end

local function both(fn: (number, string) -> ())
	fn(-1, "")
	fn(1, "2")
end

-- Two triangular sails meet along a straight vein, leaving a free trailing point.
local function sails(ctx: Ctx, rise: number, sweep: number, span: number, high: number, fan: number, low: number)
	both(function(s, suffix)
		-- Seat the hinge behind the shoulder. Leave the lower courier panel clear of the boots.
		local group = Kit.wingGroup(s)
		local pivot = ctx.rigs[group] + size(0, 0, 0.08)
		ctx.rigs[group] = pivot
		local frame = Kit.wingFrame(pivot, s, size(1, rise, sweep), size(0, -1, -0.19))
		local function panel(name: string, w: number, h: number)
			local inset = if ctx.speciesId == "cloud_courier" and h < 0 then 0.38 else -0.16
			local y = frame.YVector * math.sign(h)
			local z = frame.XVector
			fit(
				ctx,
				name .. suffix,
				CFrame.fromMatrix(frame * size((w + inset) / 2, h / 2, 0), y:Cross(z), y, z),
				size(0.205, math.abs(h), w - inset)
			)
		end
		panel("FairyWing", span, high)
		panel("FairyWingTip", fan, -low)
	end)
end

function forms.moon_maid(ctx: Ctx)
	-- A pair of moon-sickle wings and a split, ankle-length dance skirt.
	sails(ctx, 0.34, 0.57, 3.45, 1.37, 2.42, 1.51)
	both(function(s, suffix)
		quill(ctx, "Ribbon" .. suffix, V(s * 0.48, 3.59, 0.08), V(s * 1.64, 4.89, -0.1), 0.53, 0.51, V(s, 0, 0))
		quill(ctx, "Ruffle" .. suffix, V(s * 0.69, 0.14, 0.28), V(s * 0.58, 1.3, 0.19), 0.97, 0.65, V(s, 0, 0))
		get(ctx, "Ruffle" .. suffix).Name = "Overskirt" .. suffix
	end)
	fit(ctx, "Petticoat", T(0, 0.39, 0.02), size(1.79, 0.49, 1.15))
	fit(ctx, "Apron", T(0, 0.97, 0.59), size(1.15, 0.95, 0.134))
end

function forms.cloud_courier(ctx: Ctx)
	-- Two pennant feathers on a high postal cap above a full dispatch case.
	sails(ctx, 0.43, 0.49, 3.94, 1.45, 3.29, 1.65)
	both(function(s, suffix)
		quill(ctx, "HairBun" .. suffix, V(s * 0.59, 3.88, 0.29), V(s * 1.76, 5.26, -0.1), 0.66, 0.36, V(s, 0, 0))
		get(ctx, "HairBun" .. suffix).Color = C.star
	end)
	fit(ctx, "HairVisor", T(0, 3.7, 0.73) * R(-11, 0, 0), size(2.31, 0.195, 0.66))
	fit(ctx, "HairPostCap", T(0, 3.91, 0.13), size(2.17, 0.86, 1.43))
	fit(ctx, "Satchel", T(0.33, 1.09, 0.566), size(1.23, 0.85, 0.457))
	fit(ctx, "SatchelClasp", T(0.33, 1.12, 0.81) * R(0, 0, 45), size(0.39, 0.39, 0.137))
	quill(ctx, "SatchelBack", V(-0.44, 2.1, -0.33), V(-1.33, 0.49, -2.36), 0.82, 0.84, V(-1, 0, 0))
end

function forms.aurora_princess(ctx: Ctx)
	-- The high northern lights unfold above a train sweeping away from the waist.
	sails(ctx, 0.45, 0.54, 2.95, 1.47, 2.13, 1.45)
	both(function(s, suffix)
		quill(ctx, "CrownPoint" .. suffix, V(s * 0.38, 3.51, 0.67), V(s * 1.21, 4.94, 0.44), 0.54, 0.31, V(s, 0, 0))
	end)
	quill(ctx, "Capelet", V(0, 0.4, -0.17), V(0, 0.37, -2.06), 1.66, 1.98)
	fit(ctx, "CoatHem", T(0, 0.35, 0.01), size(2.73, 0.34, 1.19))
	fit(ctx, "Overskirt", T(0, 0.74, 0), size(2.16, 0.61, 1.07))
end

function forms.solar_phoenix(ctx: Ctx)
	-- Flames split into a low sunburst, each flight feather hanging from
	-- its own interval on the leading spar. The first pair trails like streamers.
	both(function(s, suffix)
		local frame = Kit.wingFrame(ctx.rigs[Kit.wingGroup(s)], s, Kit.spread(25, 14), V(0, -1, -0.35))
		fit(ctx, "WingCovert" .. suffix, frame * T(2.03, -0.17, 0), size(4.35, 0.69, 0.31))
		local function fire(name: string, x: number, y: number, w: number, h: number)
			local up = frame.YVector * math.sign(h)
			local back = frame.XVector
			fit(
				ctx,
				name,
				CFrame.fromMatrix(frame * size(x - w / 2, y + h / 2, 0), up:Cross(back), up, back),
				size(0.18, math.abs(h), w)
			)
		end
		for j, length in { 1.62, 2.06, 2.79, 3.17 } do
			local i = if s < 0 then j else j + 4
			fire(if i == 1 then "WingFeather" else "WingFeather" .. i, 0.54 + 0.9 * j, -0.44, 0.9, -length)
		end
		fire("WingTip" .. suffix, 4.51, 0.11, 1.59, 1.6)
		fire("WingClaw" .. suffix, 2.85, 0.056, 0.89, 0.88)
		quill(ctx, "TailFeather" .. suffix, V(s * 0.14, 1.07, -1.65), V(s * 1.39, 3.64, -4.59), 0.59, 0.35, V(s, 0, 0))
		quill(
			ctx,
			if s < 0 then "Flame2" else "Flame3",
			V(s * 0.27, 2.76, 0.61),
			V(s * 1.15, 4.02, -0.1),
			0.47,
			0.33,
			V(s, 0, 0)
		)
	end)
end

function forms.starlight_moth(ctx: Ctx)
	-- Rotate the entire constellation to display it above the back. The two
	-- antennae terminate in lanceolate leaf tips instead of diamond buttons.
	for _, rec in ctx.recs do
		local part = rec.part
		local group = part:GetAttribute(Kit.RIG)
		if group == "WingL" or group == "WingR" then
			local pivot = CFrame.new(ctx.rigs[group])
			part.CFrame = pivot * R(0, 0, if group == "WingL" then -30 else 30) * pivot:ToObjectSpace(part.CFrame)
		end
	end
	both(function(s, suffix)
		quill(ctx, "Feather" .. suffix, V(s * 0.36, 2.29, 1.83), V(s * 1.06, 3.36, 1.46), 0.38, 0.17, V(s, 0, 0))
	end)
end

function forms.star_koi_dragon(ctx: Ctx)
	-- Twin banners fold down from the cheek fins. A pair of hot dorsal sails
	-- breaks the line behind the antlers.
	both(function(s, suffix)
		local right = s > 0
		quill(ctx, if right then "HeadFin3" else "HeadFin", V(s * 0.94, 2.42, 1.44), V(s * 3.27, 2.9, 0.16), 1.05, 0.38)
		quill(
			ctx,
			if right then "HeadFin4" else "HeadFin2",
			V(s * 0.91, 2.08, 1.64),
			V(s * 2.96, 0.66, 0.22),
			0.85,
			0.33
		)
		quill(ctx, if right then "Fin3" else "Fin", V(s * 0.54, 0.83, -0.32), V(s * 3.78, 4.19, -2.79), 1.33, 0.44)
		quill(ctx, if right then "Fin4" else "Fin2", V(s * 0.54, 0.69, -0.23), V(s * 3.98, 2.47, -3.15), 1.12, 0.35)
		quill(ctx, "TailFin" .. suffix, V(s * 0.03, 2.04, -3.26), V(s * 2.16, 5.38, -4.09), 1.21, 0.43, V(s, 0, 0))
	end)
end

function forms.star_mammoth(ctx: Ctx)
	-- The constellation climbs over the hump as a pair of stepped ice spires.
	both(function(s, suffix)
		local shin = if s < 0 then "Star" else "Star4"
		local stone = if s < 0 then "Star2" else "Star5"
		local shard = if s < 0 then "Star3" else "Star6"
		quill(ctx, "StarLine" .. suffix, V(s * 0.54, 3.96, -0.17), V(s * 1.63, 6.5, -0.87), 0.87, 0.69, V(s, 0, 0))
		quill(ctx, shin, V(s * 1.05, 3.94, -0.21), V(s * 2.52, 5.32, -0.49), 0.49, 0.41, V(s, 0, 0))
		fit(ctx, stone, T(s * 1.12, 4.61, 0.09) * R(0, 0, 45), size(0.42, 0.42, 0.31))
		quill(ctx, shard, V(s * 0.18, 3.93, -0.49), V(s * 0.5, 5.39, -1.65), 0.33, 0.42, V(s, 0, 0))
		quill(ctx, "Ear" .. suffix, V(s * 1.26, 2.47, 1.36), V(s * 3.46, 3.24, 1.01), 2.35, 0.64)
	end)
end

function forms.caldera_titan(ctx: Ctx)
	-- Lava breaks through the iron rims in two forked jets.
	both(function(s, suffix)
		local elbow = V(s * 2.26, 3.03, -0.47)
		fit(ctx, "Chimney" .. suffix, T(s * 1.74, 2.6, -0.36) * R(-9, 0, -s * 47), size(1.37, 2.63, 1.49))
		fit(ctx, if s < 0 then "Lip2" else "Lip4", CFrame.new(elbow) * R(-8, 0, -s * 47), size(1.89, 0.56, 1.81))
		quill(ctx, if s < 0 then "Flame" else "Flame3", elbow, V(s * 3.32, 5.49, -0.79), 1.21, 1.07, V(s, 0, 0))
		quill(ctx, if s < 0 then "Flame2" else "Flame4", elbow, V(s * 4.77, 3.86, 0.12), 1.04, 0.72)
	end)
	quill(ctx, "Furnace", V(0, 1.68, 1.07), V(0, 4.55, -1.68), 1.06, 1.03)
end

function forms.ember_cerberus(ctx: Ctx)
	-- Two sentries fan outward from an elevated centre head, each with a
	-- different pair of swept fire ears. Faces travel as a single assembly.
	both(function(s, suffix)
		local offset = V(s * 0.85, 0.56, -0.27)
		local anchors: { string } = if s < 0
			then { "Head2", "Eye3", "EyeShine3", "Eye4", "EyeShine4", "Snout2", "Nose2" }
			else { "Head3", "Eye5", "EyeShine5", "Eye6", "EyeShine6", "Snout3", "Nose3" }
		for _, name in anchors do
			get(ctx, name).CFrame += offset
		end
		local a, b = V(s * 0.97, 1.56, 0.28), V(s * 2.76, 2.72, 0.74)
		fit(
			ctx,
			if s < 0 then "Neck2" else "Neck3",
			Kit.alongY((a + b) / 2, b - a),
			size(0.97, (b - a).Magnitude + 0.28, 0.93)
		)
		quill(ctx, "Ear" .. suffix, V(s * 0.21, 3.91, 1.4), V(s * 1.08, 5.91, 0.25), 0.74, 0.68, V(s, 0, 0))
		quill(ctx, if s < 0 then "Ear3" else "Ear6", V(s * 3.03, 3.06, 0.72), V(s * 4.51, 4.16, 0.11), 0.82, 0.53)
		quill(
			ctx,
			if s < 0 then "Ear4" else "Ear5",
			V(s * 2.22, 3.16, 0.81),
			V(s * 2.07, 4.28, 0.45),
			0.67,
			0.49,
			V(s, 0, 0)
		)
	end)
end

function forms.abyss_lantern(ctx: Ctx)
	-- A deep-water trawler with a cathedral of two arching luminous hooks.
	both(function(s, suffix)
		local socket = V(s * 0.58, 2.08, 0.68)
		local crown = V(s * 1.76, 3.91, 1.47)
		local light = V(s * 2.55, 2.21, 2.13)
		fit(
			ctx,
			"LureStalk" .. suffix,
			Kit.alongY((socket + crown) / 2, crown - socket),
			size(0.32, (crown - socket).Magnitude + 0.17, 0.3)
		)
		fit(
			ctx,
			"LureArm" .. suffix,
			Kit.alongY((crown + light) / 2, light - crown),
			size(0.21, (light - crown).Magnitude + 0.16, 0.22)
		)
		fit(ctx, "Lure" .. suffix, CFrame.new(light) * R(0, 0, 45), size(0.72, 0.72, 0.5))
		quill(ctx, "Fin" .. suffix, V(s * 0.76, 0.78, -0.28), V(s * 3.43, 1.61, -1.81), 0.97, 0.42)
		quill(ctx, "FinRay" .. suffix, V(s * 0.82, 0.89, -0.21), V(s * 2.91, 0.52, -1.61), 0.39, 0.29)
		quill(ctx, "Crest" .. suffix, V(s * 0.66, 1.75, 0.18), V(s * 1.16, 3.36, -1.79), 0.81, 0.38)
	end)
end

function forms.halo_unicorn(ctx: Ctx)
	-- A pegasus mantle with a single rising keel down the spine.
	both(function(s)
		local wing = Kit.wingFrame(V(0.43, 2.24, -0.11), s, size(1, 0.74, 0.41), size(0, -1, -0.29))
		Kit.wingTri(ctx, "Mantle", C.gold, wing, 3.05, 0, -3.22, 1.59, 0.245, "shiny")
		local plume = if s < 0 then "Mane3" else "Mane4"
		quill(ctx, plume, V(s * 0.47, 2.37, -0.29), V(s * 3.61, 3.78, -1.04), 1.02, 0.36)
		get(ctx, plume).Color = C.star
		get(ctx, plume).Name = if s < 0 then "Primary" else "Primary2"
	end)
	Kit.wedge(ctx, "Saddle", C.gold, T(0, 2.43, -0.46) * R(-17, 0, 0), size(0.63, 0.98, 1.45), "shiny")
end

function forms.moon_rabbit(ctx: Ctx)
	-- Long folded lop ears frame a crossed pair of moonlit streamers.
	both(function(s, suffix)
		local frame = T(s * 0.56, 3.07, 0.15) * R(-7, 0, -s * 43)
		fit(ctx, "Ear" .. suffix, frame * T(0, 0.91, 0), size(0.68, 2.08, 0.36))
		fit(ctx, "EarInner" .. suffix, frame * T(0, 0.91, 0.18), size(0.36, 1.54, 0.12))
		local hinge = frame * V(0, 1.79, 0)
		local lop = CFrame.new(hinge) * R(-12, 0, s * 22)
		Kit.box(ctx, "Velvet", "b", lop * T(0, -0.76, 0), size(0.71, 1.83, 0.48), "solid")
		Kit.box(ctx, "VelvetInner", get(ctx, "EarInner").Color, lop * T(0, -0.84, 0.24), size(0.37, 1.34, 0.13), "mark")
		local p = V(s * 0.33, 1.51, -0.37)
		local q = V(s * 1.41, 0.54, -1.36)
		Kit.seg(ctx, "Ribbon", C.gold, p, q, 0.35, "shiny")
		Kit.spikeAt(ctx, "Stream", C.auroraC, q, V(s, 0.21, -1).Unit, CFrame.identity, 1.09, 0.56, "shiny")
	end)
end

function forms.comet_seal(ctx: Ctx)
	-- A dorsal comet and bifurcated hydrofoils sweeping past the tail.
	both(function(s)
		local fin = Kit.wingFrame(V(0.49, 0.89, -0.22), s, size(1, 0.23, 1.02), size(0, -1, -0.14))
		Kit.wingTri(ctx, "Sail", C.auroraC, fin, 2.38, 0, -2.55, 1.06, 0.235, "shiny")
		Kit.wingTri(ctx, "Wake", C.star, fin, 1.84, 0, -1.98, -0.64, 0.172, "neon")
	end)
	Kit.wedge(ctx, "Dorsal", "s", T(0, 1.7, -0.62) * R(-23, 0, 0), size(0.27, 1.42, 1.91), "solid")
end

function forms.axolotl_king(ctx: Ctx)
	-- A tide organ unfurls behind the crown in two raked ranks of coral.
	both(function(s, suffix)
		local inner = if s < 0 then "StarSpot" else "StarSpot2"
		local outer = if s < 0 then "StarSpot3" else "StarSpot4"
		quill(ctx, inner, V(s * 0.26, 0.98, -0.21), V(s * 1.27, 3.04, -1.9), 0.66, 0.33, V(s, 0, 0))
		quill(ctx, outer, V(s * 0.42, 0.93, 0.21), V(s * 2.6, 2.24, -1.15), 0.74, 0.36)
		quill(ctx, "CrownPoint" .. suffix, V(s * 0.42, 1.71, 2.08), V(s * 0.82, 2.87, 1.97), 0.27, 0.23, V(s, 0, 0))
	end)
	quill(ctx, "StarSpot5", V(0, 0.94, -0.39), V(0, 3.63, -2.34), 0.73, 0.43)
	Kit.box(ctx, "Moonstone", C.auroraG, T(0, 2.58, -1.51) * R(0, 0, 45), size(0.56, 0.56, 0.59), "neon")
end

return function(ctx: Ctx)
	local form = forms[ctx.speciesId]
	if form then
		form(ctx)
	end
end
