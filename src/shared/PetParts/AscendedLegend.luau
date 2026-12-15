--!strict
-- Five-star anatomy, in the recipe's original coordinates after Evolution.
-- The caller gates on the final form. All new geometry goes through Kit so
-- variants, attachment assignment and the final bounds see the same model.
local Kit = require(script.Parent.Kit)
type Ctx = Kit.Ctx
local T, R, V = Kit.T, Kit.R, Kit.V
local box, seg, pair = Kit.box, Kit.seg, Kit.pair
local size, hex = Vector3.new, Color3.fromHex
local brass, amber, sun = hex("E78A25"), hex("FFBE43"), hex("FFE797")
local snow, ice, tide = hex("EBFDFF"), hex("6DEFFF"), hex("2476B9")
local coal, flame, rose = hex("48334E"), hex("FF572F"), hex("F34786")
local form: { [string]: (Ctx) -> () } = {}

local function blade(ctx: Ctx, name: string, paint: Kit.Paint, base: Vector3, tip: Vector3, width: number)
	local out = tip - base
	Kit.spikeAt(ctx, name, paint, base, out.Unit, CFrame.identity, out.Magnitude, width, "shiny")
end

-- A spreading orchard with drooping pairs of luminous stone fruit.
function form.elderbark_bear(ctx: Ctx)
	pair(function(s)
		seg(ctx, "Bough", "b", V(s * 0.3, 3.78, -1.05), V(s * 1.84, 4.11, -0.94), 0.32)
		box(ctx, "CrownLeaf", hex("58AE50"), T(s * 1.72, 4.38, -0.97) * R(0, 0, s * 17), size(1.48, 0.86, 1.22))
		box(ctx, "SunFruit", amber, T(s * 1.86, 3.75, -0.56) * R(0, 0, 45), size(0.54, 0.54, 0.52), "shiny")
		blade(ctx, "Shoot", "a", V(s * 1.33, 4.44, -1), V(s * 1.7, 5.35, -1.28), 0.42)
	end)
end

-- Twin stepped augers in forward-facing brass sockets.
function form.drillhorn(ctx: Ctx)
	pair(function(s)
		seg(ctx, "Yoke", coal, V(s * 0.61, 2.4, -0.23), V(s * 1.45, 2.86, -0.37), 0.55)
		local cf = T(s * 1.45, 2.86, -0.37) * R(21, -s * 12, 0)
		box(ctx, "Rotor", brass, cf, size(0.94, 0.94, 0.78), "shiny")
		box(ctx, "Bearing", sun, cf * T(0, 0, 0.42) * R(0, 0, 45), size(0.68, 0.68, 0.34), "shiny")
		box(ctx, "Bit", "a", cf * T(0, 0, 0.79), size(0.52, 0.52, 0.51), "shiny")
		blade(ctx, "Auger", amber, (cf * T(0, 0, 0.96)).Position, (cf * T(0, 0, 1.98)).Position, 0.37)
	end)
end

-- The horn becomes a sea sceptre with two harpoon barbs.
function form.tusk_narwhal(ctx: Ctx)
	pair(function(s)
		seg(ctx, "Guard", amber, V(0, 1, 1.92), V(s * 0.99, 0.34, 2.26), 0.22, "shiny")
		box(ctx, "Opal", ice, T(s * 0.99, 0.34, 2.3) * R(0, 0, 45), size(0.37, 0.37, 0.45), "neon")
		blade(ctx, "Prong", snow, V(s * 0.99, 0.34, 2.38), V(s * 1.23, 0.91, 4.04), 0.31)
		blade(ctx, "Barb", tide, V(s * 1.06, 0.52, 2.97), V(s * 1.49, 0.45, 2.67), 0.21)
		blade(ctx, "CoralEar", ice, V(s * 0.69, 1.32, 0.45), V(s * 1.51, 2.11, -0.48), 0.47)
	end)
end

-- Racing sails rise in staggered pairs from a striped dorsal saddle.
function form.highfin_orca(ctx: Ctx)
	pair(function(s)
		seg(ctx, "SailBase", tide, V(s * 0.64, 1.32, 0.59), V(s * 0.64, 1.39, -1.17), 0.46)
		for i = 0, 2 do
			local f = 0.49 - i * 0.58
			local root = V(s * 0.69, 1.51, f)
			local tip = V(s * (1.54 - i * 0.18), 2.93 - i * 0.38, f - 1.13)
			blade(ctx, "Sail", if i == 1 then snow else ice, root, tip, 0.46)
		end
		seg(ctx, "Surf", "s", V(s * 0.83, 0.66, 0.66), V(s * 1.96, 0.96, -0.86), 0.29)
		blade(ctx, "SurfTip", tide, V(s * 1.84, 0.94, -0.71), V(s * 2.56, 1.4, -1.76), 0.35)
	end)
end

-- Lanterns hang from the outer forks, clear of the long snout.
function form.antler_moose(ctx: Ctx)
	pair(function(s)
		seg(ctx, "Crook", brass, V(s * 1.53, 4.87, 1.31), V(s * 2.89, 5.64, 1.19), 0.32, "shiny")
		seg(ctx, "Hanger", coal, V(s * 2.82, 5.61, 1.19), V(s * 2.82, 4.83, 1.19), 0.14)
		box(ctx, "Lantern", sun, T(s * 2.82, 4.59, 1.19) * R(0, 45, 0), size(0.58, 0.77, 0.58), "neon")
		box(ctx, "LanternCap", brass, T(s * 2.82, 4.99, 1.19) * R(0, 45, 0), size(0.74, 0.21, 0.74), "shiny")
	end)
end

function form.starback_boar(ctx: Ctx)
	pair(function(s)
		seg(ctx, "MoonJaw", amber, V(s * 0.52, 1.44, 2.07), V(s * 1.18, 1.41, 2.61), 0.34, "shiny")
		blade(ctx, "MoonTusk", sun, V(s * 1.17, 1.41, 2.61), V(s * 1.29, 2.71, 2.98), 0.37)
	end)
	blade(ctx, "Comet", brass, V(0, 2.35, -0.18), V(0, 3.68, -1.92), 0.58)
end

function form.ember_ram(ctx: Ctx)
	pair(function(s)
		blade(ctx, "Blaze", amber, V(s * 1.34, 3.72, 0.63), V(s * 2.14, 5.27, 0.26), 0.66)
	end)
end

function form.cinder_griffin(ctx: Ctx)
	pair(function(s)
		local root = V(s * 0.09, 1.98, -2.59)
		blade(ctx, "FireTail", flame, root, V(s * 0.98, 3.24, -3.62), 0.4)
		blade(ctx, "SunQuill", amber, V(s * 0.55, 3.61, 1), V(s * 1.38, 4.99, 0.31), 0.46)
	end)
end

-- Fanned neck membrane with an eye spot on each lobe.
function form.hypno_chameleon(ctx: Ctx)
	pair(function(s)
		for i = 0, 2 do
			local cf = T(s * 0.47, 1.03, 1.24) * R(0, s * 9, s * (i * 42 - 97))
			box(ctx, "Ruff", if i == 1 then "a" else hex("22BBA1"), cf * T(0, 0.69, 0), size(0.85, 1.62, 0.18))
			local eye = cf * T(0, 1.18, 0.11) * R(0, 0, 45)
			if i == 1 then
				box(ctx, "HypnoRing", coal, eye, size(0.43, 0.43, 0.11))
			end
			box(ctx, "HypnoSpot", sun, eye * T(0, 0, if i == 1 then 0.06 else 0), size(0.24, 0.24, 0.08), "neon")
		end
	end)
end

function form.gilled_hellbender(ctx: Ctx)
	pair(function(s)
		for i = 0, 1 do
			local elbow = V(s * (1.53 + i * 0.37), 1.8 - i * 0.87, 0.89)
			seg(ctx, "GillArch", flame, V(s * 1.08, 1.01, 1.21), elbow, 0.25)
			blade(ctx, "GillFan", rose, elbow, elbow + V(s * 0.64, 0.56, -0.86), 0.38)
			if i == 0 then
				blade(ctx, "GillComb", sun, elbow, elbow + V(s * 0.74, -0.14, -0.21), 0.22)
			end
		end
	end)
	blade(ctx, "DorsalRay", rose, V(0, 0.71, -0.85), V(0, 1.99, -1.92), 0.55)
end

function form.polar_cub(ctx: Ctx)
	pair(function(s)
		box(ctx, "IceMantle", tide, T(s * 0.84, 1.84, -0.38) * R(0, 0, -s * 15), size(0.85, 0.62, 1.21), "shiny")
		for i = 0, 2 do
			local root = V(s * (0.96 - i * 0.21), 1.98, -0.19 - i * 0.36)
			blade(
				ctx,
				"Aurora",
				if i == 1 then snow else ice,
				root,
				root + V(s * (1.09 - i * 0.33), 0.88 + i * 0.44, -0.44),
				0.5
			)
		end
		box(ctx, "SnowGem", snow, T(s * 1.25, 1.78, -0.43) * R(45, 0, 0), size(0.19, 0.42, 0.42), "neon")
	end)
end

-- Branch the small blowhole spray into an arcing, double cascade.
function form.beluga(ctx: Ctx)
	seg(ctx, "Jet", tide, V(0, 2, 0.73), V(0, 3.09, 0.18), 0.35, "shiny")
	pair(function(s)
		local lip = V(s * 0.83, 3.5, -0.02)
		local drop = V(s * 1.68, 3.19, -0.22)
		seg(ctx, "Fountain", ice, V(0, 3.02, 0.21), lip, 0.37, "shiny")
		seg(ctx, "Arc", ice, lip, drop, 0.3, "shiny")
		seg(ctx, "Fall", tide, drop, V(s * 1.86, 2.6, -0.37), 0.23, "shiny")
		box(ctx, "Foam", snow, T(s * 1.85, 2.55, -0.37) * R(0, 0, 45), size(0.38, 0.38, 0.41), "shiny")
		blade(ctx, "Splash", snow, lip, lip + V(s * 0.51, 0.48, -0.24), 0.21)
		blade(ctx, "Droplet", ice, V(s * 0.35, 2.42, 0.57), V(s * 1.23, 2.41, 0.42), 0.25)
	end)
end

-- A glacier splits the high shoulder into three peaks.
function form.musk_ox(ctx: Ctx)
	blade(ctx, "Summit", snow, V(0, 2.53, 0.33), V(0, 4.19, -0.46), 0.91)
	pair(function(s)
		blade(ctx, "Glacier", ice, V(s * 0.61, 2.37, 0.55), V(s * 1.56, 3.66, -0.12), 0.72)
	end)
end

function form.cloud_crane(ctx: Ctx)
	pair(function(s)
		local root = V(s * 0.18, 2.84, -1.11)
		for i = 0, 2 do
			local mid = V(s * (0.49 + i * 0.35), 3.74 - i * 0.4, -2.21 + i * 0.24)
			local tip = mid + V(s * 0.26, 0.52 - i * 0.37, -1.65)
			seg(ctx, "Train", if i == 1 then coal else snow, root, mid, 0.33)
			blade(ctx, "Plume", if i == 1 then amber else snow, mid, tip, 0.38)
		end
		blade(ctx, "SunRay", amber, V(s * 0.17, 4.84, 0.86), V(s * 0.43, 5.27, -0.31), 0.18)
	end)
end

-- Reforge the two existing smoke puffs into angled exhaust flames.
function form.ironclad_golem(ctx: Ctx)
	for _, rec in ctx.recs do
		local p = rec.part :: Part
		if p.Name == "Smoke" or p.Name == "Smoke2" then
			local side = math.sign(p.CFrame.X)
			p.CFrame = T(side * 1.58, 3.56, -0.46) * R(22, 0, -side * 37)
			p.Size = size(0.62, 1.58, 0.59)
			p.Color = flame
			p.Material = Enum.Material.Neon
			p.Shape = Enum.PartType.Wedge
			rec.shape = "wedge"
			rec.finish = "neon"
		end
	end
	box(ctx, "Boiler", brass, T(0, 2.29, 0.75) * R(0, 0, 45), size(0.61, 0.61, 0.31), "shiny")
end

function form.shieldhorn(ctx: Ctx)
	pair(function(s)
		local socket = T(s * 1.59, 3.1, 0.6) * R(-8, 0, s * 45)
		box(ctx, "CrestBoss", brass, socket, size(0.77, 0.77, 0.54), "shiny")
		box(ctx, "CrestStone", ice, socket * T(0, 0, 0.28), size(0.45, 0.45, 0.15), "neon")
		blade(ctx, "ShieldBlade", amber, V(s * 1.62, 3.24, 0.57), V(s * 2.81, 4.84, -0.07), 0.64)
	end)
end

function form.mist_steed(ctx: Ctx)
	blade(ctx, "Moonspire", amber, V(0, 5.07, 1.81), V(0, 6.98, 2.56), 0.43)
	pair(function(s)
		blade(ctx, "Vapor", ice, V(s * 0.39, 4.47, 0.36), V(s * 1.38, 5.4, -1.77), 0.54)
	end)
end

-- At the cap, the wing diamonds unfold into golden rays. Keep their
-- original contact and rig, and sweep the two waist ribbons down the skirt.
function form.sir_briar(ctx: Ctx)
	pair(function(s)
		local ray = ctx.model:FindFirstChild(if s < 0 then "FairyWingSpark" else "FairyWingSpark2") :: BasePart
		local bow = ctx.model:FindFirstChild(if s < 0 then "Bow" else "Bow2") :: BasePart
		ray.CFrame *= R(0, 0, s * 25) * T(-s * 0.74, 0, 0)
		ray.Size = size(2.19, 0.3, 0.17)
		bow.CFrame = T(s * 0.56, 0.99, 0.63) * R(0, 0, -s * 25)
		bow.Size = size(1.19, 0.3, 0.22)
	end)
end

return function(ctx: Ctx)
	local fn = form[ctx.speciesId]
	if fn then
		fn(ctx)
	end
end
