--!strict
-- A flame koi breaching a waterfall. The forked caudal fin rises above
-- a low tail bend, leaving the pedestal contact on the broad belly.
local Kit = require(script.Parent.Kit)
local Features = require(script.Parent.Features)
local T, R, V = Kit.T, Kit.R, Kit.V
local box, seg, pair = Kit.box, Kit.seg, Kit.pair
local size, hex = Vector3.new, Color3.fromHex
local plans: { [string]: Kit.PlanFn } = {}
local ink, wine, flame = hex("2B152B"), hex("8D1234"), hex("FF4221")
local gilt, sun, pearl = hex("FF9C18"), hex("FFF086"), hex("FFF5E3")

-- A broad root swept to a point. The hint chooses the leading edge so
-- both halves can share the same recipe without reversing a wedge.
local function vane(
	ctx: Kit.Ctx,
	name: string,
	color: Color3,
	root: Vector3,
	tip: Vector3,
	hint: Vector3,
	width: number,
	depth: number
)
	local back = (root - tip).Unit
	local up = (hint - back * hint:Dot(back)).Unit
	local frame = CFrame.fromMatrix((root + tip + up * width) * 0.5, up:Cross(back), up, back)
	Kit.wedge(ctx, name, color, frame, size(depth, width, (root - tip).Magnitude))
end

function plans.star_koi_dragon(ctx: Kit.Ctx, a: Kit.Anatomy)
	a.body, a.bodySize = T(0, 0.68, -0.76), size(1.59, 1.36, 1.85)
	box(ctx, "Body", pearl, a.body, a.bodySize)
	box(ctx, "Seg", flame, T(0, 1.42, 0.31) * R(39, 0, 0), size(1.49, 1.36, 1.88))
	box(ctx, "Seg", flame, T(0, 0.71, -2.02) * R(-11, 0, 0), size(1.26, 1.1, 1.37))
	box(ctx, "Seg", wine, T(0, 1.25, -2.91) * R(-43, 0, 0), size(0.99, 0.89, 1.47))
	box(ctx, "TailTip", pearl, T(0, 1.95, -3.4) * R(-63, 0, 0), size(0.74, 0.7, 1.14))
	vane(ctx, "Crest", gilt, V(0, 1.61, 0.27), V(0, 2.87, -2.28), Vector3.yAxis, 0.81, 0.42)

	a.head, a.headSize = T(0, 2.4, 1.32), size(2.24, 1.73, 1.73)
	Kit.mass(ctx, "Head", flame, a.head, a.headSize)
	a.eyeMode = "fixed"
	a.eyeScale = 0.54 / (0.32 * a.headSize.Y)
	ctx.flags.eyeRim = sun
	ctx.flags.eyeRimGrow = 0.23
	ctx.flags.eyeFrameSnug = true
	pair(function(s)
		table.insert(a.eyePos, T(s * 0.59, 2.47, 2.185))
	end)
	Features.eyes(ctx, a)
	box(ctx, "Snout", pearl, T(0, 1.98, 2.38), size(1.35, 0.38, 0.86))
	box(ctx, "Jaw", gilt, T(0, 1.56, 2.14), size(1.42, 0.27, 1.11))
	box(ctx, "Mouth", ink, T(0, 1.74, 2.4), size(1.29, 0.19, 0.83), "mark")
	box(ctx, "Star", sun, T(0, 3.04, 2.16) * R(0, 0, 45), size(0.44, 0.44, 0.24), "neon")
	pair(function(s)
		local function p(x: number, y: number, f: number): Vector3
			return V(s * x, y, f)
		end
		box(ctx, "Brow", ink, T(s * 0.62, 2.88, 2.26) * R(0, 0, s * 29), size(1.08, 0.22, 0.22), "mark")
		if ctx.has.horns_straight then
			seg(ctx, "Horn", wine, p(0.54, 3.06, 1.29), p(1.08, 3.91, 0.49), 0.33)
			seg(ctx, "Horn", gilt, p(1.04, 3.85, 0.56), p(1.23, 4.8, -0.17), 0.23)
			seg(ctx, "Horn", sun, p(1.02, 3.86, 0.53), p(1.83, 4.18, 0.32), 0.18, "neon")
		end
		if ctx.has.barbels then
			seg(ctx, "Barbel", gilt, p(0.54, 1.94, 2.68), p(1.74, 1.58, 2.98), 0.13)
			seg(ctx, "Barbel", sun, p(1.7, 1.59, 2.97), p(2.28, 2.47, 2.42), 0.11, "neon")
		end
		vane(ctx, "HeadFin", wine, p(0.95, 2.23, 1.81), p(2.11, 3.33, -0.16), Vector3.yAxis, 0.72, 0.39)
		vane(ctx, "HeadFin", gilt, p(0.9, 1.92, 1.5), p(1.94, 2.49, -0.56), Vector3.yAxis, 0.54, 0.31)
		vane(ctx, "Fin", flame, p(0.55, 0.79, -0.22), p(2.35, 1.57, -2.47), Vector3.yAxis, 0.86, 0.28)
		vane(ctx, "Fin", gilt, p(0.58, 0.54, -0.29), p(1.95, 0.62, -2.73), Vector3.yAxis, 0.59, 0.24)
		vane(ctx, "TailFin", flame, p(0.02, 2.04, -3.24), p(1.72, 3.78, -4.76), V(s, 0, 0), 0.84, 0.54)
	end)
end
return plans
