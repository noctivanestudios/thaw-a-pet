--!strict
-- Original guardian silhouettes. Kit coordinates face forward along -Z.
local Kit = require(script.Parent.Kit)
local Features = require(script.Parent.Features)

type Ctx = Kit.Ctx
type Anatomy = Kit.Anatomy
local plans: { [string]: Kit.PlanFn } = {}
local T, R, V = Kit.T, Kit.R, Kit.V
local box, mass, seg, pair = Kit.box, Kit.mass, Kit.seg, Kit.pair
local size = Vector3.new
local hex = Color3.fromHex
local coal, ivory, sun = hex("332334"), hex("FFF3CB"), hex("FFF496")

local function face(ctx: Ctx, a: Anatomy, spread: number, y: number, d: number, brow: Kit.Paint)
	a.eyeMode = "fixed"
	a.eyeScale = d / (0.32 * math.min(a.headSize.X, a.headSize.Y))
	local front = a.head * T(0, y, a.headSize.Z / 2)
	pair(function(s)
		table.insert(a.eyePos, front * T(s * spread, 0, 0))
	end)
	Features.eyes(ctx, a)
	pair(function(s)
		box(
			ctx,
			"Brow",
			brow,
			front * T(s * spread, 0.73 * d, 0.03) * R(0, 0, s * 19),
			size(d * 1.22, d * 0.28, 0.16),
			"mark"
		)
	end)
end

-- Hammered brass stacks rise from a single molten seam running down the back.
function plans.caldera_titan(ctx: Ctx, a: Anatomy)
	local basalt = hex("492936")
	a.body, a.bodySize = T(0, 1.23, 0), size(2.88, 1.59, 3.16)
	mass(ctx, "Body", basalt, a.body, a.bodySize)
	a.head, a.headSize = T(0, 1.21, 1.94), size(2.52, 1.44, 1.54)
	mass(ctx, "Head", "b", a.head, a.headSize)
	face(ctx, a, 0.69, 0.11, 0.43, "s")
	box(ctx, "Muzzle", "s", T(0, 0.92, 2.73), size(1.6, 0.43, 0.57))
	box(ctx, "Chin", basalt, T(0, 0.61, 2.57), size(1.84, 0.32, 0.7))
	box(ctx, "Furnace", "a", T(0, 2.03, -0.09), size(1.45, 0.39, 2.73), "neon")
	pair(function(s)
		box(ctx, "Nostril", coal, T(s * 0.49, 1.01, 2.99), size(0.22, 0.11, 0.12), "mark")
		for _, f in { 0.98, -1.03 } do
			box(ctx, "Leg", "b", T(s * 1.43, 0.78, f) * R(0, 0, s * 22), size(0.86, 1.23, 0.91))
			box(ctx, "Foot", basalt, T(s * 1.68, 0.25, f + 0.14), size(0.93, 0.5, 1.16))
		end
		box(ctx, "Plate", "b", T(s * 1.18, 1.77, -0.05), size(1.08, 0.67, 2.39))
		local root = T(s * 1.04, 1.9, -0.18) * R(0, 0, -s * 14)
		box(ctx, "Chimney", basalt, root * T(0, 0.84, 0), size(1.04, 1.94, 1.14))
		box(ctx, "Lip", "s", root * T(0, 0.39, 0), size(1.18, 0.24, 1.29), "shiny")
		box(ctx, "Lip", "b", root * T(0, 1.74, 0), size(1.38, 0.4, 1.46))
		box(ctx, "Flame", "a", root * T(0, 2.28, 0) * R(0, 0, 45), size(0.94, 0.94, 0.93), "neon")
		box(ctx, "Flame", sun, root * T(0, 2.1, 0.42) * R(0, 0, 45), size(0.49, 0.49, 0.24), "neon")
		seg(ctx, "Gill", "a", V(s * 1.07, 1.29, 1.98), V(s * 1.93, 1.89, 1.55), 0.33, "neon")
	end)
	seg(ctx, "Tail", "b", V(0, 1.11, -1.37), V(0, 0.59, -2.58), 0.92)
	seg(ctx, "Tail", basalt, V(0, 0.59, -2.58), V(0, 0.96, -3.43), 0.59)
	box(ctx, "TailFlame", "a", T(0, 1.23, -3.62) * R(42, 0, 0), size(0.59, 1.23, 0.55), "neon")
end

-- The low fists bear its weight. A fork of living wood cradles the amber bud.
function plans.thorn_regent(ctx: Ctx, a: Anatomy)
	local wood, leaf = hex("714631"), hex("48D275")
	a.body, a.bodySize = T(0, 2.06, 0), size(2.84, 2.78, 1.92)
	mass(ctx, "Body", "b", a.body, a.bodySize)
	box(ctx, "Chest", wood, T(0, 2.02, 0.94) * R(0, 0, 45), size(1.45, 1.45, 0.42))
	box(ctx, "Heart", "a", T(0, 1.89, 1.17) * R(0, 0, 45), size(0.59, 0.59, 0.25), "neon")
	a.head, a.headSize = T(0, 3.41, 0.87), size(2.09, 1.72, 1.5)
	mass(ctx, "Head", "s", a.head, a.headSize)
	face(ctx, a, 0.54, 0.09, 0.44, "b")
	box(ctx, "Muzzle", wood, T(0, 3.02, 1.69), size(1.41, 0.64, 0.57))
	box(ctx, "Nose", coal, T(0, 3.21, 1.96), size(0.72, 0.28, 0.18), "mark")
	box(ctx, "Vine", wood, T(0, 4.13, 0.89), size(2.28, 0.33, 1.1))
	box(ctx, "CrownGem", "a", T(0, 4.45, 1.27) * R(0, 0, 45), size(0.55, 0.55, 0.44), "neon")
	pair(function(s)
		box(ctx, "Leg", "b", T(s * 0.83, 0.76, -0.33), size(1.04, 1.52, 1.35))
		box(ctx, "Shoulder", "s", T(s * 1.66, 2.96, 0.07) * R(0, 0, -s * 20), size(1.59, 1.35, 1.76))
		seg(ctx, "Arm", "b", V(s * 1.81, 2.82, 0.06), V(s * 2.12, 1.15, 1.06), 1.22)
		mass(ctx, "Fist", wood, T(s * 2.08, 0.84, 1.16), size(1.72, 1.68, 1.76))
		box(ctx, "Thumb", "s", T(s * 1.36, 1.02, 1.7) * R(0, 0, s * 22), size(0.52, 0.76, 0.65))
		Kit.spikeAt(
			ctx,
			"Thorn",
			ivory,
			V(s * 1.94, 3.35, 0.04),
			V(s * 0.75, 1, -0.25).Unit,
			CFrame.identity,
			1.03,
			0.62
		)
		Kit.spikeAt(ctx, "Fang", ivory, V(s * 0.52, 3.02, 1.96), V(0, -1, 0.2).Unit, CFrame.identity, 0.45, 0.18)
		seg(ctx, "Vine", wood, V(s * 0.63, 4.12, 0.89), V(s * 1.28, 4.87, 0.55), 0.32)
		seg(ctx, "Leaf", leaf, V(s * 1.14, 4.75, 0.6), V(s * 1.94, 5.05, 0.45), 0.35)
		Kit.spikeAt(ctx, "Thorn", "s", V(s * 1.22, 4.8, 0.55), V(-s * 0.18, 1, 0).Unit, CFrame.identity, 0.79, 0.31)
	end)
end

-- Twin beacons hang from an armored brow, above a saw-toothed lower jaw.
function plans.abyss_lantern(ctx: Ctx, a: Anatomy)
	local reef, dusk = hex("4FB6BE"), hex("100D29")
	a.body, a.bodySize = T(0, 1.33, -0.19), size(1.92, 1.83, 2.64)
	mass(ctx, "Body", "b", a.body, a.bodySize)
	a.head, a.headSize = T(0, 1.69, 1.21), size(2.25, 1.42, 1.56)
	mass(ctx, "Head", "s", a.head, a.headSize)
	face(ctx, a, 0.61, 0.12, 0.45, "a")
	box(ctx, "Maw", dusk, T(0, 0.84, 1.45), size(1.84, 0.79, 1.01))
	box(ctx, "Jaw", "b", T(0, 0.43, 1.37), size(2.07, 0.43, 1.55))
	pair(function(s)
		local elbow = V(s * 0.92, 2.99, 1.1)
		seg(ctx, "LureStalk", "b", V(s * 0.51, 2.1, 0.67), elbow, 0.19)
		seg(ctx, "LureArm", reef, elbow, V(s * 1.04, 2.84, 2.17), 0.15)
		box(ctx, "Lure", "a", T(s * 1.04, 2.69, 2.19) * R(0, 0, 45), size(0.46, 0.46, 0.47), "neon")
		for i = 1, 2 do
			local x = s * (0.14 + 0.44 * (i - 1))
			Kit.spikeAt(
				ctx,
				"Fang",
				ivory,
				V(x, 1.13, 1.98),
				V(0, -1, 0.16).Unit,
				CFrame.identity,
				if i == 2 then 0.55 else 0.37,
				0.21
			)
			Kit.spikeAt(
				ctx,
				"Tooth",
				ivory,
				V(x + s * 0.22, 0.57, 2.04),
				V(0, 1, 0.08).Unit,
				CFrame.identity,
				if i == 2 then 0.45 else 0.29,
				0.17
			)
		end
		seg(ctx, "Fin", "s", V(s * 0.81, 1.31, 0.21), V(s * 1.39, 0.63, -1.43), 0.41)
		seg(ctx, "FinRay", "a", V(s * 0.88, 1.06, 0.32), V(s * 1.43, 0.39, -1.01), 0.14, "neon")
		seg(ctx, "Crest", "b", V(s * 0.71, 2.01, 0.81), V(s * 1.29, 2.59, -0.61), 0.39)
		box(ctx, "Gill", "a", T(s * 0.96, 1.64, -0.32) * R(45, 0, 0), size(0.16, 0.32, 0.32), "neon")
	end)
	seg(ctx, "Tail", "s", V(0, 1.41, -1.16), V(0, 1.02, -2.58), 0.92)
	seg(ctx, "Tail", "b", V(0, 1.02, -2.49), V(0, 1.57, -3.25), 0.55)
	for _, s in { -1, 1 } do
		seg(ctx, "Fluke", reef, V(0, 1.53, -3.11), V(0, 1.61 + s * 1.1, -3.77), 0.37)
	end
end

-- A semicircular instrument rises from the saddle. Each half is connected
-- to the same central mast, leaving the feather rig free to sweep below it.
function plans.astrolabe_crane(ctx: Ctx, a: Anatomy)
	local ruby = hex("EA4356")
	a.body, a.bodySize = T(0, 1.19, 0), size(1.32, 1.16, 2.01)
	mass(ctx, "Body", "b", a.body, a.bodySize)
	seg(ctx, "Neck", "b", V(0, 1.48, 0.56), V(0, 2.21, 0.29), 0.56)
	seg(ctx, "Neck", "b", V(0, 2.17, 0.29), V(0, 2.92, 0.89), 0.51)
	a.head, a.headSize = T(0, 2.96, 0.94), size(1.21, 0.98, 1.08)
	mass(ctx, "Head", "b", a.head, a.headSize)
	face(ctx, a, 0.33, 0.03, 0.29, "s")
	box(ctx, "Crest", ruby, T(0, 3.44, 0.81), size(0.69, 0.24, 0.71))
	Kit.wedge(ctx, "Beak", "a", T(0, 2.81, 1.81) * R(5, 0, 0), size(0.37, 0.27, 0.98))
	seg(ctx, "Tail", "s", V(0, 1.27, -0.76), V(0, 1.79, -2.16), 0.48)
	box(ctx, "Mast", "a", T(0, 2.64, -0.77), size(0.15, 2.59, 0.14), "shiny")
	box(ctx, "Sun", "a", T(0, 3.96, -0.77) * R(0, 0, 45), size(0.57, 0.57, 0.25), "shiny")
	box(ctx, "Star", sun, T(0, 3.96, -0.77), size(0.51, 0.51, 0.34), "neon")
	pair(function(s)
		box(ctx, "Leg", "s", T(s * 0.29, 0.48, 0.13), size(0.14, 0.95, 0.19))
		box(ctx, "Foot", "a", T(s * 0.29, 0.1, 0.26), size(0.26, 0.2, 0.57))
		local f = Kit.wingFrame(V(0.52, 1.41, 0.62), s, V(1, 0.49, 0.04), V(0, -0.29, -1))
		local parts = {
			Kit.wingBox(ctx, "Wing", "b", f, -0.1, 1.22, -1.04, 0, 0.21),
			Kit.wingBox(ctx, "Trim", "a", f, -0.04, 1.22, 0, 0.15, 0.19, "shiny"),
			Kit.wingTri(ctx, "Feather", "s", f, 1.22, 0, 1.24, -0.35, 0.18),
			Kit.wingTri(ctx, "Feather", "a", f, 1.22, -0.35, 1.01, -0.35, 0.17, "shiny"),
			Kit.wingTri(ctx, "Feather", "s", f, 1.22, -0.7, 0.76, -0.34, 0.16),
		}
		Kit.rig(ctx, Kit.wingGroup(s), f.Position, parts)
		local prev = V(0, 3.93, -0.77)
		for i = 1, 4 do
			local theta = math.rad(19 * i)
			local nextPoint = V(s * 1.93 * math.sin(theta), 2 + 1.93 * math.cos(theta), -0.77)
			seg(ctx, "Arc", "a", prev, nextPoint, 0.13, "shiny")
			prev = nextPoint
		end
	end)
end

return plans
