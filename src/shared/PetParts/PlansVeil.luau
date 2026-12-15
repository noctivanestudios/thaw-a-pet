--!strict
-- A floating black reliquary with one slit pupil. The lid, iris and
-- reflections sit on separate depth planes above the faceted shell.
local Kit = require(script.Parent.Kit)
local T, R, V = Kit.T, Kit.R, Kit.V
local box, seg = Kit.box, Kit.seg
local size, hex = Vector3.new, Color3.fromHex
local plans: { [string]: Kit.PlanFn } = {}
local void, obsidian, dusk = hex("080711"), hex("191324"), hex("36203F")
local garnet, scarlet, hot = hex("800F3B"), hex("FA174B"), hex("FFD5C7")

local function barb(
	ctx: Kit.Ctx,
	name: string,
	c: Color3,
	root: Vector3,
	tip: Vector3,
	w: number,
	depth: number
): BasePart
	local back = (root - tip).Unit
	local up = V(back.Y, -back.X, 0).Unit * math.sign(w)
	local frame = CFrame.fromMatrix((root + tip + up * math.abs(w)) * 0.5, up:Cross(back), up, back)
	return Kit.wedge(ctx, name, c, frame, size(depth, math.abs(w), (tip - root).Magnitude))
end

function plans.veiled_eye(ctx: Kit.Ctx, a: Kit.Anatomy)
	a.body, a.bodySize = T(0, 1.98, 0), size(2.33, 1.66, 1.54)
	box(ctx, "Body", "b", a.body, a.bodySize)
	box(ctx, "BodyCore", obsidian, a.body * R(0, 0, 45), size(1.91, 1.91, 1.39))
	box(ctx, "Shell", "s", T(0, 1.98, -0.54) * R(0, 0, 45), size(1.55, 1.55, 0.94))
	box(ctx, "Seal", garnet, T(0, 1.98, -1.01) * R(0, 0, 45), size(0.93, 0.93, 0.18))
	box(ctx, "Seal", void, T(0, 1.98, -1.11) * R(0, 0, 45), size(0.69, 0.69, 0.15))
	box(ctx, "Iris", garnet, T(0, 1.98, 0.77) * R(0, 0, 45), size(1.54, 1.54, 0.18))
	box(ctx, "Sclera", hot, T(0, 1.98, 0.85), size(1.95, 0.67, 0.15))
	box(ctx, "Iris", void, T(0, 1.98, 0.92) * R(0, 0, 45), size(1.13, 1.13, 0.14))
	box(ctx, "Eye", "a", T(0, 1.98, 1.01) * R(0, 0, 45), size(0.94, 0.94, 0.15), "neon")
	box(ctx, "Pupil", void, T(0, 1.98, 1.08), size(0.26, 1.04, 0.14), "mark")
	box(ctx, "Pupil", hot, T(0, 1.97, 1.155), size(0.064, 0.57, 0.06), "neon")
	Kit.oneSided("one_light", {
		box(ctx, "EyeShine", "shine", T(-0.115, 2.22, 1.15) * R(0, 0, 45), size(0.17, 0.17, 0.08)),
	})
	box(ctx, "Pendant", void, T(0, 0.64, 0.1), size(0.31, 1.28, 0.36))
	box(ctx, "Drop", scarlet, T(0, 0.37, 0.27) * R(0, 0, 45), size(0.37, 0.37, 0.13), "neon")
	Kit.pair(function(s)
		local function p(x: number, y: number, f: number): Vector3
			return V(s * x, y, f)
		end
		barb(ctx, "Lid", dusk, p(0.43, 2.58, 0.94), p(1.38, 2.32, 0.87), -0.31 * s, 0.2)
		barb(ctx, "Lid", void, p(0.56, 1.61, 0.93), p(1.28, 1.85, 0.89), 0.25 * s, 0.19)
		barb(ctx, "Thorn", obsidian, p(0.38, 2.78, 0.18), p(0.7, 3.99, -0.25), -0.46 * s, 0.46)
		seg(ctx, "Tendril", dusk, p(0.51, 1.25, 0.05), p(0.95, 0.61, 0.42), 0.21)
		barb(ctx, "Tendril", void, p(0.88, 0.67, 0.44), p(0.52, 0.09, 0.7), 0.22 * s, 0.24)
		-- A hinged arch and curved, separated claws. Each side travels
		-- as one wing, keeping the bright fracture inside its dark spar.
		local root = p(0.95, 2.19, -0.27)
		local knee = p(1.71, 3.31, -0.59)
		local elbow = p(2.58, 3.58, -0.87)
		Kit.rig(ctx, Kit.wingGroup(s), root, {
			seg(ctx, "WingArm", void, root, knee, 0.39),
			seg(ctx, "WingArm", obsidian, knee, elbow, 0.32),
			seg(ctx, "WingVein", garnet, root + V(0, 0, 0.2), knee + V(0, 0, 0.2), 0.1),
			barb(ctx, "WingClaw", dusk, p(2.29, 3.51, -0.87), p(2.95, 4.18, -0.6), -0.34 * s, 0.25),
			barb(ctx, "WingFinger", void, p(2.32, 3.55, -0.9), p(2.79, 1.57, -0.98), 0.43 * s, 0.41),
			barb(ctx, "WingFinger", obsidian, p(1.94, 3.4, -0.78), p(2.32, 1.29, -1.03), 0.42 * s, 0.33),
			barb(ctx, "WingFinger", dusk, p(1.55, 3.16, -0.61), p(1.75, 1.37, -0.8), 0.39 * s, 0.28),
			barb(ctx, "WingClaw", garnet, p(1.71, 3.28, -0.42), p(1.99, 4.14, -0.36), -0.28 * s, 0.23),
		})
	end)
end
return plans
