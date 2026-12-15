--!strict
-- Distinct regalia for the original Celestial pets. These transforms are in
-- recipe space, before PetBuilder fits evolved models or applies a variant.
local Kit = require(script.Parent.Kit)
type Ctx = Kit.Ctx
local V, T, R = Vector3.new, Kit.T, Kit.R
local C, box, pair = Kit.C, Kit.box, Kit.pair

local function get(ctx: Ctx, name: string): BasePart
	return ctx.model:FindFirstChild(name) :: BasePart
end

-- The crown and the swept fins share a taper in each head's frontal plane.
local function plume(ctx: Ctx, name: string, color: Color3, base: CFrame, side: number, width: number, height: number)
	Kit.wingTri(ctx, name, color, base, side * width / 2, 0, -side * width, height, 0.15, "shiny")
end

-- The centre-based 5★ enlargement pushes a long fin back into the body.
-- Recut the root, leaving the free end at its original world-space position.
local function axolotl(ctx: Ctx)
	local fin = get(ctx, "TailFin")
	fin.Size -= V(0, 0.206, 0)
	fin.CFrame *= CFrame.new(0, 0.103, 0)
	local head = get(ctx, "Head").CFrame
	local circlet = head * T(0, 0.717, 0.393)
	box(ctx, "CrownBand", C.goldDeep, circlet, V(1.39, 0.19, 0.32), "shiny")
	box(ctx, "CrownGem", C.auroraG, circlet * T(0, 0.144, 0.187) * R(0, 0, 45), V(0.28, 0.28, 0.11), "neon")
	box(ctx, "CrownPeak", C.gold, circlet * T(0, 0.282, 0) * R(0, 0, 45), V(0.39, 0.39, 0.16), "shiny")
	pair(function(s: number)
		plume(ctx, "CrownPoint", C.gold, circlet * T(s * 0.528, 0.04, 0) * R(0, 0, -s * 24), s, 0.27, 0.52)
		box(ctx, "Brow", C.dark, head * T(s * 0.78, 0.432, 0.844) * R(0, 0, s * 15), V(0.59, 0.1, 0.142), "mark")
		box(ctx, "Cheek", C.pink, head * T(s * 0.756, -0.275, 0.827), V(0.386, 0.107, 0.107), "mark")
	end)
end

local function seal(ctx: Ctx)
	-- A pointed blue-white comet and streaming whiskers on either cheek.
	local head = get(ctx, "Head").CFrame
	local muzzle = get(ctx, "Muzzle").CFrame
	box(ctx, "CrownStar", C.star, head * T(0, 0.55, 0.591) * R(0, 0, 45), V(0.29, 0.29, 0.143), "neon")
	pair(function(s: number)
		plume(ctx, "CrownFin", C.auroraC, head * T(s * 0.347, 0.55, 0.29) * R(-19, 0, -s * 30), s, 0.225, 0.577)
		box(ctx, "Brow", C.auroraC, head * T(s * 0.408, 0.47, 0.627) * R(0, 0, s * 14), V(0.5, 0.112, 0.14), "shiny")
		box(
			ctx,
			"Whisker",
			C.ivory,
			muzzle * T(s * 0.664, 0.09, 0.142) * R(0, 0, s * 10),
			V(0.594, 0.062, 0.083),
			"mark"
		)
		box(
			ctx,
			"Whisker",
			C.ivory,
			muzzle * T(s * 0.62, -0.07, 0.139) * R(0, 0, -s * 11),
			V(0.492, 0.062, 0.083),
			"mark"
		)
	end)
end

local function moth(ctx: Ctx)
	-- Keep the wing triangles' seated edges fixed. At 5★ the evolved trailing
	-- points would otherwise sit below the legs and raise the entire rig.
	for _, suffix in { "", "2" } do
		local tail = get(ctx, "WingTail" .. suffix)
		tail.Size -= V(0, 0.446, 0)
		tail.CFrame *= CFrame.new(0, -0.223, 0)
	end
	local head = get(ctx, "Head").CFrame
	pair(function(s: number)
		plume(ctx, "Brow", C.auroraV, head * T(s * 0.307, 0.225, 0.443) * R(0, 0, -s * 46), s, 0.134, 0.425)
	end)
end

local function unicorn(ctx: Ctx)
	local neck = get(ctx, "Neck").CFrame
	box(ctx, "Gorget", C.gold, neck * T(0, 0.06, 0), V(0.872, 0.259, 0.88), "shiny")
	box(ctx, "Pendant", C.crystal, neck * T(0, -0.06, 0.453) * R(0, 0, 45), V(0.281, 0.281, 0.15), "neon")
end

local function rabbit(ctx: Ctx)
	-- Paired lacquered combs frame a moonstone between the ears.
	local head = get(ctx, "Head").CFrame
	box(ctx, "CrownBand", C.goldDeep, head * T(0, 0.73, 0.571), V(1.23, 0.15, 0.217), "shiny")
	box(ctx, "CrownGem", C.auroraC, head * T(0, 0.772, 0.713) * R(0, 0, 45), V(0.359, 0.359, 0.21), "neon")
	pair(function(s: number)
		plume(ctx, "CrownTine", C.gold, head * T(s * 0.477, 0.751, 0.607) * R(0, 0, -s * 45), s, 0.207, 0.658)
	end)
end

-- The three fairies already fill all 40 slots. Recut their existing costume
-- pieces to retain the original rig, body clearances and animation groups.
local function maid(ctx: Ctx)
	local band = get(ctx, "Headband")
	band.Color = C.auroraV
	band.Size = V(1.21, 0.52, 0.671)
	for _, suffix in { "", "2" } do
		local bow = get(ctx, "Ribbon" .. suffix)
		bow.Color = C.gold
		bow.Size = V(0.79, 0.65, bow.Size.Z)
		get(ctx, "SleeveCuff" .. suffix).Color = C.auroraV
	end
	get(ctx, "Petticoat").Color = C.auroraV
end

local function courier(ctx: Ctx)
	local cap = get(ctx, "HairPostCap")
	cap.Size = V(1.91, 0.564, 1.146)
	cap.CFrame *= T(0, 0.022, 0)
	local visor = get(ctx, "HairVisor")
	visor.Size = V(1.79, 0.147, 0.453)
	local clasp = get(ctx, "SatchelClasp")
	clasp.Size = V(0.268, 0.268, 0.103)
	clasp.Material = Enum.Material.Neon
end

local function princess(ctx: Ctx)
	local gem = get(ctx, "CrownGem")
	gem.Material = Enum.Material.Neon
	gem.Color = C.auroraG
	for _, suffix in { "", "2" } do
		local point = get(ctx, "CrownPoint" .. suffix)
		point.CFrame *= T(0, 0.017, 0.056) * R(0, 0, -math.sign(point.CFrame.X) * 29)
		point.Size = V(0.32, 0.756, 0.215)
	end
	local ornament = get(ctx, "Brooch")
	ornament.Size = V(0.297, 0.297, 0.128)
	ornament.Color = C.crystal
end

local finishers: { [string]: (Ctx) -> () } = {
	axolotl_king = axolotl,
	comet_seal = seal,
	starlight_moth = moth,
	halo_unicorn = unicorn,
	moon_rabbit = rabbit,
	moon_maid = maid,
	cloud_courier = courier,
	aurora_princess = princess,
}
-- Open the whole wing about the existing hinge so that inlays stay seated.
local spans: { [string]: number } = {
	solar_phoenix = 1.24,
	starlight_moth = 1.27,
	moon_maid = 1.36,
	cloud_courier = 1.55,
	aurora_princess = 1.28,
}

return function(ctx: Ctx)
	local span = spans[ctx.speciesId]
	if span then
		for _, rec in ctx.recs do
			local part = rec.part
			local group = part:GetAttribute(Kit.RIG)
			if group == "WingL" or group == "WingR" then
				part.CFrame += (part.CFrame.Position - ctx.rigs[group]) * (span - 1)
				part.Size *= span
				if ctx.speciesId == "moon_maid" then
					local pivot = ctx.rigs[group]
					local lift = R(0, 0, 7.55 * math.sign(pivot.X))
					part.CFrame = CFrame.new(pivot) * lift * (part.CFrame - pivot)
				end
			end
		end
	end
	local finish = finishers[ctx.speciesId]
	if finish then
		finish(ctx)
	end
end
