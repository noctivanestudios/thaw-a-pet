--!strict
-- Shared pet features built on a plan's anatomy: ears, snouts, tails, eyes and mouths, all from
-- blocks and wedges (owner 2026-12-04: cubes and rectangles, not ovals or balls). Each recipe value
-- (p.ears, p.snout, p.tail) has one builder; unknown values raise an error so a new recipe can
-- never silently lose a part.
--
-- Eyes are flat dark rectangles on the front face of the head with a small white highlight in the
-- upper corner (a cream square frame behind them on dark heads: owner decision 2026-12-04, keep the
-- cream eye ring), so they read at phone distance.

local Kit = require(script.Parent.Kit)
local PetEyes = require(script.Parent.Parent.Config.PetEyes)

type Ctx = Kit.Ctx
type Anatomy = Kit.Anatomy

local V, T, R = Kit.V, Kit.T, Kit.R

local Features = {}

Features.EARS = {
	"none",
	"long",
	"tuft",
	"tiny",
	"pointy",
	"round",
	"round_big",
	"floppy",
	"huge",
	"wide",
	"bat",
	"deer",
	"nub",
	"side",
	"feather",
}
Features.SNOUTS =
	{ "none", "short", "long", "muzzle", "trunk", "tube", "flat", "beak", "duckbill", "taper", "hook", "cone" }
Features.TAILS = {
	"none",
	"stub",
	"fluffy",
	"curl",
	"curl_long",
	"long",
	"whip",
	"paddle",
	"thick",
	"ringed",
	"flame",
	"fin",
	"spiral",
	"fan",
	"taper",
	"blade",
	"brush",
	"glider",
	"cat",
	"prehensile",
}

local function rotOf(cf: CFrame): CFrame
	return cf.Rotation
end

-- ears ------------------------------------------------------------------------------------------

-- the root of an ear on the head's top face, `inset` studs in from its side edge (head-local x
-- never closer to the middle than `minX`)
local function earRoot(A: Anatomy, s: number, inset: number, minX: number, back: number): Vector3
	local S = A.headSize
	local c = Kit.stepOf(S)
	local x = math.max(S.X / 2 - c - inset, minX)
	return A.head * Vector3.new(s * x, S.Y / 2, back * S.Z)
end

-- triangular ear: a wedge turned so the triangle faces forwards, right angle on the inner side
local function wedgeEar(ctx: Ctx, A: Anatomy, s: number, h: number, w: number, t: number, tilt: number): Vector3
	local H = A.head
	local root = earRoot(A, s, w * 0.3, w * 0.62, 0.05)
	local frame = CFrame.new(root) * rotOf(H) * R(-6, -s * 8, -s * tilt) * CFrame.new(0, h / 2 - h * 0.14, 0)
	local turn = R(0, if s < 0 then 90 else -90, 0)
	Kit.wedge(ctx, "Ear", "b", frame * turn, Vector3.new(t, h, w))
	Kit.wedge(
		ctx,
		"EarInner",
		"s",
		frame * CFrame.new(-s * w * 0.1, -h * 0.1, -t * 0.55) * turn,
		Vector3.new(t * 0.5, h * 0.62, w * 0.58)
	)
	return frame * Vector3.new(-s * w * 0.5, h * 0.5, 0)
end

function Features.ears(ctx: Ctx, A: Anatomy, kind: string)
	if kind == "none" then
		return
	end
	local H, S = A.head, A.headSize
	local e = math.min(S.X, S.Y) / 1.2
	Kit.pair(function(s: number)
		local tip: Vector3
		if ctx.speciesId == "longsnout" then
			-- Broad, dark-edged ears with the cups turned forward to listen.
			local root = earRoot(A, s, 0.18 * e, 0.44 * e, 0.06)
			local frame = CFrame.new(root) * rotOf(H) * R(ctx.p.earSweep or 35, s * 14, -s * (ctx.p.earFan or 18))
			Kit.box(ctx, "Ear", "a", frame * T(0, 0.51 * e, 0), Vector3.new(0.51, 1.36, 0.24) * e)
			Kit.box(ctx, "EarInner", "s", frame * T(0, 0.53 * e, 0.12 * e), Vector3.new(0.31, 0.99, 0.09) * e)
			tip = frame * Vector3.new(0, 1.19 * e, 0)
		elseif kind == "long" then
			local h, w, t = 1.3 * e, 0.4 * e, 0.22 * e
			local moon = ctx.speciesId == "moon_rabbit"
			if moon then
				-- Paired gold-lined ears stand close together over the little mortar.
				w = 0.41 * e
			end
			local root = earRoot(A, s, w * 0.3, w * 0.7, 0.08)
			-- A hare folds its ears back in flight. The moss bun fans them around its tuft.
			local fan = if moon then 5 else ctx.p.earFan or 10
			local frame = CFrame.new(root) * rotOf(H) * R(ctx.p.earSweep or -8, -s * 6, -s * fan)
			Kit.box(ctx, "Ear", "b", frame * CFrame.new(0, h * 0.42, 0), Vector3.new(w, h, t))
			Kit.box(
				ctx,
				"EarInner",
				if moon then ctx.pal.a elseif ctx.speciesId == "snow_hare" then ctx.pal.s:Lerp(ctx.pal.a, 0.28) else "s",
				frame * CFrame.new(0, h * 0.46, -t * 0.5),
				Vector3.new(w * 0.52, h * 0.7, 0.08)
			)
			tip = frame * Vector3.new(0, h * 0.92, 0)
		elseif ctx.speciesId == "cinder_griffin" then
			-- A pair of broad swept plumes over the hawk's pale crown.
			local root = earRoot(A, s, 0.14 * e, 0.27 * e, 0)
			local f = CFrame.new(root) * rotOf(H) * R(32, -s * 10, -s * 17)
			Kit.wedge(ctx, "Ear", "b", f * T(0, 0.39 * e, 0), Vector3.new(0.32, 1.04, 0.48) * e)
			Kit.wedge(ctx, "EarInner", "s", f * T(0, 0.31 * e, 0.08 * e), Vector3.new(0.34, 0.75, 0.38) * e)
			tip = f * V(0, 0.85 * e, -0.24 * e)
		elseif ctx.speciesId == "arctic_kit" then
			-- A short triangular fox ear with an inset of cool grey underfur.
			local h, w = 0.5354 * e, 0.6 * e
			local root = earRoot(A, s, w * 0.3, w * 0.63, 0.05)
			local frame = CFrame.new(root) * rotOf(H) * R(-6, -s * 8, -s * 19) * T(0, h * 0.35, 0)
			local turn = R(0, if s < 0 then 90 else -90, 0)
			Kit.wedge(ctx, "Ear", "b", frame * turn, Vector3.new(0.23 * e, h, w))
			Kit.wedge(
				ctx,
				"EarInner",
				ctx.pal.s:Lerp(ctx.pal.a, 0.46),
				frame * T(-s * w * 0.09, -h * 0.06, 0.13 * e) * turn,
				Vector3.new(0.09 * e, h * 0.64, w * 0.62)
			)
			tip = frame * Vector3.new(-s * w * 0.5, h * 0.5, 0)
		elseif kind == "tuft" then
			tip = wedgeEar(ctx, A, s, 0.62 * e, 0.5 * e, 0.16 * e, 12)
			Kit.seg(ctx, "EarTuft", "a", tip - Vector3.new(0, 0.08 * e, 0), tip + Vector3.new(0, 0.3 * e, 0), 0.12 * e)
			tip += Vector3.new(0, 0.3 * e, 0)
		elseif kind == "feather" then
			-- a low feather tuft on the outer corner of the crown, an owlet's (likeness review
			-- 2026-12-04: tall upright tufts read as a horned owl's, an upright wedge as a cat's
			-- ear): a ramp rising outwards to a short vertical outer edge
			local h, w, t = 0.3 * e, 0.46 * e, 0.36 * e
			local cx = S.X / 2 - Kit.stepOf(S) - w / 2 + 0.06 * e
			local f = -S.Z * 0.1
			local cf = H * CFrame.new(s * cx, S.Y / 2 + h / 2 - 0.04, f) * R(0, if s < 0 then -90 else 90, 0)
			Kit.wedge(ctx, "Ear", "b", cf, Vector3.new(t, h, w))
			tip = H * Vector3.new(s * (cx + w / 2), S.Y / 2 + h - 0.04, f)
		elseif kind == "pointy" then
			tip = wedgeEar(ctx, A, s, 0.8 * e, 0.6 * e, 0.2 * e, 12)
		elseif kind == "huge" then
			tip = wedgeEar(ctx, A, s, 1.4 * e, 0.9 * e, 0.2 * e, 18)
		elseif kind == "bat" then
			tip = wedgeEar(ctx, A, s, 1.05 * e, 0.72 * e, 0.18 * e, 14)
		elseif kind == "round" or kind == "round_big" then
			-- a square ear with a square inner patch on its front
			local d = (if kind == "round" then 0.56 else 0.95) * e
			local root = earRoot(A, s, d * 0.3, d * 0.6, 0.05)
			-- Nest the bear's ears in the hood of fur to reveal the birch behind them.
			if ctx.speciesId == "elderbark_bear" then
				root -= H.UpVector * (0.24 * d)
			elseif ctx.speciesId == "dream_tapir" then
				-- Small rounded ears tucked into the crown above a long snout.
				root -= H.UpVector * (0.16 * d)
			end
			local frame = CFrame.new(root) * rotOf(H) * R(0, -s * 8, -s * 14)
			Kit.box(ctx, "Ear", "b", frame * CFrame.new(0, d * 0.36, 0), Vector3.new(d, d, 0.22 * e))
			Kit.box(
				ctx,
				"EarInner",
				"s",
				frame * CFrame.new(0, d * 0.4, -0.11 * e),
				Vector3.new(d * 0.56, d * 0.5, 0.08)
			)
			tip = frame * Vector3.new(0, d * 0.86, 0)
		elseif ctx.speciesId == "eclipse_owlbear" then
			-- A horned owl's ear tufts rise above the eyes. Set them forward of the
			-- shoulder and keep even their evolved span inside the bear's stance.
			local d = 0.5 * e
			local root = earRoot(A, s, 0.15 * d, 0.6 * d, -0.14)
			local frame = CFrame.new(root) * rotOf(H) * R(0, -s * 8, -s * 22)
			local turn = R(0, -s * 90, 0)
			Kit.wedge(ctx, "Ear", "b", frame * T(0, d * 0.2, 0) * turn, Vector3.new(0.2 * e, d * 0.56, d))
			Kit.wedge(
				ctx,
				"EarInner",
				"s",
				frame * T(-s * d * 0.12, d * 0.12, 0.1 * e) * turn,
				Vector3.new(0.08, d * 0.32, d * 0.62)
			)
			tip = frame * Vector3.new(-s * d * 0.5, d * 0.48, 0)
		elseif kind == "nub" then
			-- a low rounded tab on the top corner (martens, pumas, beavers): wide, half as tall as
			-- a round ear, leaning out
			local d = (if ctx.speciesId == "quarry_shrew" then 0.41 else 0.5) * e
			local root = earRoot(A, s, d * 0.25, d * 0.6, 0.0)
			local frame = CFrame.new(root) * rotOf(H) * R(0, -s * 8, -s * 22)
			Kit.box(ctx, "Ear", "b", frame * CFrame.new(0, d * 0.2, 0), Vector3.new(d, d * 0.56, 0.2 * e))
			Kit.box(
				ctx,
				"EarInner",
				"s",
				frame * CFrame.new(0, d * 0.22, -0.1 * e),
				Vector3.new(d * 0.56, d * 0.3, 0.08)
			)
			tip = frame * Vector3.new(0, d * 0.48, 0)
		elseif kind == "side" then
			-- A monkey's cupped outer ears turn forward to reveal the pale inner folds.
			local root = H * Vector3.new(s * S.X * 0.407, S.Y * 0.06, -0.15 * S.Z)
			local frame = CFrame.new(root) * rotOf(H) * R(0, -s * 19, 0)
			Kit.box(ctx, "Ear", "b", frame * T(s * 0.125 * e, 0, 0), Vector3.new(0.344, 0.58, 0.21) * e)
			Kit.box(ctx, "EarInner", "s", frame * T(s * 0.155 * e, 0, 0.11 * e), Vector3.new(0.24, 0.34, 0.08) * e)
			tip = frame * Vector3.new(s * 0.32 * e, 0.29 * e, 0)
		elseif ctx.speciesId == "polar_cub" then
			-- Separate upright ears leave a clear notch even when the cub grows.
			local centre = H * Vector3.new(s * 0.4194 * e, S.Y / 2 + 0.0774 * e, -0.025 * S.Z)
			Kit.box(
				ctx,
				"Ear",
				ctx.pal.b:Lerp(ctx.pal.a, 0.13),
				CFrame.new(centre) * rotOf(H) * R(0, 0, -s * 2),
				Vector3.new(0.30, 0.3598, 0.28) * e
			)
			tip = centre + H.UpVector * 0.185 * e
		elseif kind == "tiny" then
			local root = earRoot(A, s, 0.18 * e, 0.3 * e, -0.05)
			Kit.box(
				ctx,
				"Ear",
				"b",
				CFrame.new(root) * rotOf(H) * R(0, 0, -s * 12) * CFrame.new(0, 0.08 * e, 0),
				Vector3.new(0.36, 0.3, 0.22) * e
			)
			tip = root + Vector3.new(0, 0.22 * e, 0)
		elseif kind == "floppy" and ctx.speciesId == "coal_piglet" then
			-- Broad pig ears fan out at the crown, folding forward at the tips.
			local root = H * T(s * S.X * 0.35, S.Y * 0.38, S.Z * 0.2)
			local frame = root * R(-14, -s * 14, -s * 34)
			Kit.box(ctx, "Ear", "b", frame * T(0, 0.16 * e, 0), Vector3.new(0.5, 0.53, 0.22) * e)
			local flap = frame * T(0, 0.34 * e, 0.11 * e) * R(-58, 0, 0)
			Kit.box(ctx, "Ear", "s", flap * T(0, 0.12 * e, 0), Vector3.new(0.4, 0.32, 0.16) * e)
			tip = flap * V(0, 0.28 * e, 0)
		elseif kind == "floppy" and ctx.speciesId == "forge_golem_pup" then
			-- Hinged steel ears tilt forward to listen. At 45 degrees the two
			-- edges of the side profile together project to the old 0.95 even as the hinge opens.
			local root = H * T(s * S.X / 2, S.Y * 0.32, -0.10 * S.Z)
			local frame = root * R(0, 0, s * 14) * T(s * 0.1 * e, -0.36 * e, 0) * R(45, 0, 0)
			local length = 0.95 * math.sqrt(2) - 0.32
			Kit.box(ctx, "Ear", "s", frame, Vector3.new(0.24, length, 0.32) * e)
			tip = frame * V(0, -length * 0.5 * e, 0)
		elseif kind == "floppy" then
			-- hangs from the top edge down the side of the head
			local root = H * Vector3.new(s * S.X / 2, S.Y * 0.32, -0.02 * S.Z)
			local frame = CFrame.new(root) * rotOf(H) * R(0, 0, s * 14)
			Kit.box(ctx, "Ear", "b", frame * CFrame.new(s * 0.1 * e, -0.36 * e, 0), Vector3.new(0.24, 0.95, 0.56) * e)
			tip = frame * Vector3.new(s * 0.12 * e, -0.8 * e, 0)
		elseif kind == "deer" then
			-- a broad flat ear from the top corner of the head, pointing out to the side and a little
			-- up (a deer's or fawn's, not a rabbit's upright pair), its inner side facing forwards
			local len, w, t = 0.85 * e, 0.42 * e, 0.14 * e
			-- Set the ears forward of the low crystal tines, including at five stars.
			local root = earRoot(A, s, 0.1 * e, 0.2 * e, if ctx.speciesId == "gildhorn_stag" then -0.29 else 0.12)
			local frame = CFrame.new(root) * rotOf(H) * R(-10, -s * 10, -s * 58)
			Kit.box(ctx, "Ear", "b", frame * CFrame.new(0, len * 0.42, 0), Vector3.new(w, len, t))
			Kit.box(
				ctx,
				"EarInner",
				"s",
				frame * CFrame.new(0, len * 0.48, -t * 0.5),
				Vector3.new(w * 0.52, len * 0.62, 0.08)
			)
			tip = frame * Vector3.new(0, len * 0.92, 0)
		elseif kind == "wide" then
			local root = H * Vector3.new(s * S.X / 2, S.Y * 0.12, 0.06 * S.Z)
			local frame = CFrame.new(root) * rotOf(H) * R(0, s * 12, s * 8)
			Kit.box(ctx, "Ear", "b", frame * CFrame.new(s * 0.1 * e, -0.15 * e, 0), Vector3.new(0.18, 1.25, 1.05) * e)
			tip = frame * Vector3.new(s * 0.1 * e, 0.45 * e, 0)
		else
			error(`PetBuilder: unknown ears "{kind}"`)
		end
		table.insert(A.earTips, tip)
	end)
end

-- snouts ----------------------------------------------------------------------------------------

-- box snouts: the main box (size, centre height and forward share in units of the head scale `e`)
-- and the nose on it (nil: two nostrils on its front)
type BoxSnout = {
	name: string,
	size: Vector3,
	y: number,
	z: number,
	nose: Vector3?,
	noseY: number,
	noseZ: number,
	-- a narrower box in front of the main one, its bottom on the main box's bottom (a snout that
	-- tapers to a point: armadillos, pangolins, opossums); the nose then sits on its front
	tip: Vector3?,
}

local BOX_SNOUTS: { [string]: BoxSnout } = {
	short = {
		name = "Muzzle",
		size = Vector3.new(0.62, 0.42, 0.4),
		y = -0.02,
		z = 0.3,
		nose = Vector3.new(0.26, 0.16, 0.14),
		noseY = 0.12,
		noseZ = 0.8,
	},
	long = {
		name = "Snout",
		size = Vector3.new(0.52, 0.42, 0.9),
		y = -0.04,
		z = 0.36,
		nose = Vector3.new(0.28, 0.18, 0.16),
		noseY = 0.1,
		noseZ = 0.86,
	},
	muzzle = {
		name = "Muzzle",
		size = Vector3.new(0.86, 0.54, 0.5),
		y = -0.04,
		z = 0.24,
		nose = Vector3.new(0.36, 0.22, 0.16),
		noseY = 0.14,
		noseZ = 0.74,
	},
	-- a square pig snout with two dark nostrils on its front
	flat = { name = "Snout", size = Vector3.new(0.66, 0.5, 0.36), y = 0, z = 0.32, noseY = 0, noseZ = 0.82 },
	taper = {
		name = "Snout",
		size = Vector3.new(0.6, 0.46, 0.5),
		y = -0.08,
		z = 0.4,
		nose = Vector3.new(0.2, 0.15, 0.12),
		noseY = 0,
		noseZ = 0,
		tip = Vector3.new(0.41, 0.34, 0.35),
	},
}

-- the head-local height the eyes (with their cream frame) stay under: the head's top step, or the
-- brim of a hat (`ctx.flags.hatLine`, a share of the head height above its middle)
function Features.hatTop(ctx: Ctx, A: Anatomy): number
	local S = A.headSize
	local top = S.Y / 2 - Kit.stepOf(S)
	local hat = tonumber(ctx.flags.hatLine)
	return if hat then math.min(top, hat * S.Y - 0.03) else top
end

-- One eye size across the catalogue (owner 2026-12-10: the eyes did not read as one style). The
-- plan's eye height (`A.eyeScale` times 0.32 of the head's short side) is held between these shares
-- of the face height: the head's, or the body's on a plan without a Head part (whales, fish,
-- slimes), whose eyes sit on the body's front. The band was 0.40 to 0.55 of the head slab measured
-- by the pet audit, which is 0.30 to 0.42 of the full head; it lifted the gopher, the foal, the
-- whales and the octopus and brought down the crane, the wyvern, the star, the manta and the
-- biggest slime eyes.
Features.EYE_BAND = { 0.30, 0.42 }

-- The eye height (studs, before the recipe scale) the eyes, the snout room and the face patches
-- use, and the plan's own eye height before the band. Eyes the plan places itself (`fixed`: frog
-- bumps, cone turrets, hammer head, object faces), eyes on stalks (sized to the eyeball) and closed
-- blind eyes keep the plan's size, as does a species whose fx sets `ctx.flags.eyeOwnSize` (a
-- likeness that needs other eyes).
function Features.eyeHeight(ctx: Ctx, A: Anatomy): (number, number)
	local S = A.headSize
	local d = A.eyeScale * 0.32 * math.min(S.X, S.Y)
	if
		A.eyeMode == "fixed"
		or ctx.flags.eyeStyle == "blind"
		or (tonumber(ctx.flags.eyeStalk) or 0) > 0
		or ctx.flags.eyeOwnSize
	then
		return d, d
	end
	local face = if ctx.model:FindFirstChild("Head") then S else A.bodySize
	local h = if A.eyeMode == "top" then face.Z else face.Y
	return math.clamp(d, Features.EYE_BAND[1] * h, Features.EYE_BAND[2] * h), d
end

-- The eye height and the eye frames (on the head box, before a head-less plan seats them on the
-- body) of a plan: its own `A.eyePos` for fixed eyes, else Features.eyeFrames. An eye the band makes
-- bigger keeps its bottom edge where the plan drew it and grows upwards (under the head's top and a
-- hat), so it never reaches further down towards the mouth or the snout.
function Features.eyePlan(ctx: Ctx, A: Anatomy): (number, { CFrame })
	local d, plan = Features.eyeHeight(ctx, A)
	if A.eyeMode == "fixed" then
		return d, A.eyePos
	end
	local S = A.headSize
	local y = A.eyeY
	if d > plan and A.eyeMode ~= "top" then
		y += (d - plan) / S.Y
	end
	return d, Features.eyeFrames(A.head, S, A.eyeMode, A.eyeSpread, y, d, A.snoutTop, Features.hatTop(ctx, A))
end

-- the highest a snout may reach on the face (head-local y) and leave room above it for the eyes
local function snoutCeiling(ctx: Ctx, A: Anatomy): number
	return Features.hatTop(ctx, A) - 1.24 * (Features.eyeHeight(ctx, A)) - 0.04
end

function Features.snout(ctx: Ctx, A: Anatomy, kind: string)
	local H, S = A.head, A.headSize
	local e = math.min(S.X, S.Y) / 1.2
	local y0 = -0.3 * S.Y / 2
	local F = CFrame.new(H * Vector3.new(0, y0, -S.Z / 2)) * rotOf(H)
	local spec = BOX_SNOUTS[kind]
	if kind == "none" then
		A.nose = F.Position
		return
	elseif ctx.speciesId == "longsnout" then
		-- Root the tapered muzzle under the eyes. The blunt end dips towards the soil.
		local p0 = F * V(0, 0.02 * e, -0.08 * e)
		local p1 = F * V(0, -0.17 * e, 0.43 * e)
		local p2 = F * V(0, -0.47 * e, 0.93 * e)
		Kit.seg(ctx, "Snout", "b", p0, p1, 0.52 * e)
		Kit.seg(ctx, "Snout", "s", p1, p2, 0.43 * e)
		local pad = Kit.facing(p2, p2 - p1, Vector3.yAxis)
		Kit.box(ctx, "Nose", "a", pad, Vector3.new(0.5, 0.37, 0.2) * e)
		Kit.pair(function(s: number)
			Kit.box(ctx, "Nostril", Kit.C.dark, pad * T(s * 0.12 * e, 0, 0.1 * e), Vector3.new(0.11, 0.15, 0.06) * e)
		end)
		A.nose = pad * V(0, 0, 0.1 * e)
		A.snoutTop = y0 + 0.29 * e
	elseif ctx.speciesId == "quarry_shrew" then
		-- A pale, pointed muzzle with a turned-up tip and splayed sensory whiskers.
		local pad = F * T(0, -0.1 * e, 0.19 * e)
		Kit.box(ctx, "Snout", "s", pad, Vector3.new(0.77, 0.48, 0.49) * e)
		local tip = F * V(0, 0.055 * e, 0.76 * e)
		Kit.seg(ctx, "Snout", "s", pad.Position + H.LookVector * 0.14 * e, tip, 0.34 * e)
		Kit.box(ctx, "Nose", "a", CFrame.new(tip) * rotOf(H), Vector3.new(0.29, 0.25, 0.21) * e)
		Kit.pair(function(s: number)
			for _, dy in { -1, 1 } do
				Kit.seg(
					ctx,
					"Whisker",
					"s",
					pad * V(s * 0.29 * e, dy * 0.08 * e, 0.13 * e),
					pad * V(s * 0.76 * e, dy * 0.24 * e, 0.26 * e),
					0.074 * e
				)
			end
		end)
		A.nose = tip
		A.snoutTop = y0 + 0.26 * e
	elseif ctx.speciesId == "coal_piglet" then
		-- The broad ember-coloured nose has two dark openings set into the flat front.
		local top = math.min(y0 + 0.16 * e, snoutCeiling(ctx, A))
		local pad = F * T(0, top - y0 - 0.26 * e, 0.2 * e)
		Kit.box(ctx, "Snout", "s", pad * T(0, 0, -0.15 * e), Vector3.new(0.74, 0.46, 0.35) * e)
		Kit.box(ctx, "Snout", "a", pad, Vector3.new(0.92, 0.52, 0.19) * e)
		Kit.pair(function(s: number)
			Kit.box(ctx, "Nostril", Kit.C.dark, pad * T(s * 0.2 * e, 0, 0.095 * e), Vector3.new(0.15, 0.25, 0.08) * e)
		end)
		A.nose = pad * V(0, 0, 0.095 * e)
		A.snoutTop = top
	elseif spec then
		-- the box sits under the eyes: drop it (and its nose) below the ceiling, at most until it
		-- hangs 0.12 e under the chin, and squash it from the top for the rest
		local m = spec.size * e
		local yc = y0 + spec.y * e
		local ny = y0 + spec.noseY * e
		local top = math.max(yc + m.Y / 2, if spec.nose then ny + spec.nose.Y * e / 2 else -math.huge)
		local over = top - snoutCeiling(ctx, A)
		if over > 0 then
			local drop = math.clamp((yc - m.Y / 2) - (-S.Y / 2 - 0.12 * e), 0, over)
			local squash = math.min(over - drop, 0.4 * m.Y)
			yc -= drop + squash / 2
			ny -= drop + squash
			m -= Vector3.new(0, squash, 0)
			top -= drop + squash
		end
		local front = CFrame.new(H * Vector3.new(0, 0, -S.Z / 2)) * rotOf(H)
		Kit.box(ctx, spec.name, "s", front * T(0, yc, m.Z * spec.z), m)
		local noseAt = front * T(0, ny, m.Z * spec.noseZ)
		local tip = spec.tip
		if tip then
			local q = tip * e
			local ty = yc - (m.Y - q.Y) / 2
			local tf = m.Z * (spec.z + 0.5) - 0.08 * e + q.Z / 2
			Kit.box(ctx, spec.name, "s", front * T(0, ty, tf), q)
			noseAt = front * T(0, ty + q.Y * 0.12, tf + q.Z / 2)
		end
		A.nose = noseAt.Position
		if spec.nose then
			-- `darkNose`: a dark grey nose instead of the accent (a stone pup's; likeness re-check
			-- 2026-12-04: an orange nose read as a beak)
			Kit.box(
				ctx,
				"Nose",
				if ctx.p.darkNose or ctx.speciesId == "dambuilder" then Kit.C.dark else "a",
				noseAt,
				(if ctx.speciesId == "polar_cub" then Vector3.new(0.435, 0.22, 0.16) else spec.nose) * e
			)
		else
			Kit.pair(function(s: number)
				Kit.box(ctx, "Nostril", "a", noseAt * T(s * 0.14 * e, 0, 0), Vector3.new(0.12, 0.17, 0.08) * e)
			end)
		end
		A.snoutTop = top
	elseif kind == "trunk" then
		local p0 = F * V(0, 0.08 * e, -0.08 * e)
		local p1 = F * V(0, -0.1 * e, 0.5 * e)
		local p2 = F * V(0, -0.6 * e, 0.74 * e)
		Kit.seg(ctx, "Trunk", "b", p0, p1, 0.44 * e)
		Kit.seg(ctx, "Trunk", "b", p1, p2, 0.34 * e)
		A.nose = F * V(0, -0.78 * e, 0.8 * e)
		Kit.box(ctx, "Nose", "a", CFrame.new(A.nose) * rotOf(H), Vector3.new(0.32, 0.18, 0.32) * e)
		A.snoutTop = y0 + 0.3 * e
	elseif kind == "tube" then
		local p0 = F * V(0, 0.02 * e, -0.1 * e)
		local p1 = F * V(0, -0.2 * e, 1.0 * e)
		Kit.seg(ctx, "Snout", "s", p0, p1, 0.32 * e)
		A.nose = p1 + (p1 - p0).Unit * (0.06 * e)
		Kit.box(ctx, "Nose", "a", Kit.facing(A.nose, p1 - p0, Vector3.yAxis), Vector3.new(0.38, 0.3, 0.12) * e)
		A.snoutTop = y0 + 0.2 * e
	elseif ctx.speciesId == "cinder_griffin" then
		-- The ochre upper bill carries a dark downward hook at its end.
		Kit.wedge(ctx, "Beak", Kit.C.flameO, F * T(0, 0.015 * e, 0.23 * e), Vector3.new(0.59, 0.44, 0.63) * e)
		Kit.wedge(ctx, "BeakLow", "a", F * T(0, -0.22 * e, 0.445 * e) * R(180, 0, 0), Vector3.new(0.42, 0.41, 0.31) * e)
		A.nose = (F * T(0, -0.39 * e, 0.6 * e)).Position
		A.snoutTop = y0 + 0.235 * e
	elseif kind == "beak" then
		-- the upper beak a wedge: flat underside, back on the face, sloping down to the tip
		Kit.wedge(ctx, "Beak", "a", F * T(0, 0.06 * e, 0.3 * e), Vector3.new(0.42, 0.32, 0.6) * e)
		Kit.box(ctx, "BeakLow", "a", F * T(0, -0.14 * e, 0.16 * e), Vector3.new(0.32, 0.12, 0.32) * e)
		A.nose = (F * T(0, 0, 0.56 * e)).Position
		A.snoutTop = y0 + 0.22 * e
	elseif kind == "hook" then
		-- a short hooked beak (an owlbear's; likeness review 2026-12-04: the long pointed beak read
		-- as a falcon's) seated in the face (blind re-check 3, 2026-12-05: a wedge hinged on the face
		-- by its top edge read as pinched and nearly loose): its tall back sunk into the face, its
		-- slope running down to the point, tipped down a little so the point hooks under
		-- (round 4 render: a big beak high on the face pushed the eyes to its top and showed from
		-- the front as a plug) small, low, and mostly sunk
		local width = if ctx.speciesId == "eclipse_owlbear" then 0.38 else 0.34
		local sz = Vector3.new(width, 0.42, 0.4) * e
		Kit.wedge(ctx, "Beak", "a", F * T(0, -0.1 * e, sz.Z / 2 - 0.15 * e) * R(-12, 0, 0), sz)
		A.nose = (F * T(0, -0.28 * e, 0.22 * e)).Position
		A.snoutTop = y0 + 0.12 * e
	elseif kind == "cone" then
		-- a one-piece tapering snout (a pangolin's; blind re-check 3, 2026-12-05: a box with a narrower
		-- box and a nose on its front read as a two-step plug): one wedge, its tall back sunk into the
		-- face and its top sloping down to the tip, in the light coat colour
		local sz = Vector3.new(0.5, 0.42, 0.78) * e
		Kit.wedge(ctx, "Snout", "s", F * T(0, -0.04 * e, sz.Z / 2 - 0.1 * e), sz)
		A.nose = (F * T(0, -0.04 * e - sz.Y * 0.4, sz.Z - 0.1 * e)).Position
		A.snoutTop = y0 - 0.04 * e + sz.Y / 2
	elseif kind == "duckbill" then
		Kit.box(ctx, "Bill", "a", F * T(0, 0.02 * e, 0.3 * e), Vector3.new(0.78, 0.18, 0.66) * e)
		Kit.box(ctx, "BillLow", "a", F * T(0, -0.1 * e, 0.22 * e), Vector3.new(0.62, 0.12, 0.5) * e)
		A.nose = (F * T(0, 0.02 * e, 0.62 * e)).Position
		A.snoutTop = y0 + 0.11 * e
	else
		error(`PetBuilder: unknown snout "{kind}"`)
	end
end

-- tails -----------------------------------------------------------------------------------------

function Features.tail(ctx: Ctx, A: Anatomy, kind: string)
	local B = A.tailBase
	local t = A.tailScale
	local mode = A.tailMode
	local base = B.Position
	-- air points follow the tail base frame; ground points use absolute heights
	local function P(x: number, y: number, f: number): Vector3
		return B * V(x * t, y * t, f * t)
	end
	local function G(x: number, y: number, f: number): Vector3
		local q = B * V(x * t, 0, f * t)
		return Vector3.new(q.X, y, q.Z)
	end
	local lowY = math.max(0.16, base.Y * 0.4)
	if kind == "none" then
		A.tailTip = base
		return
	elseif kind == "stub" then
		if ctx.speciesId == "dusty_mole" then
			local tip = P(0, -0.41, -0.31)
			Kit.seg(ctx, "Tail", ctx.pal.s:Lerp(ctx.pal.a, 0.5), P(0, 0.02, 0.08), tip, 0.2 * t)
			A.tailTip = tip
			return
		end
		local c = P(0, 0.08, -0.12)
		Kit.box(ctx, "Tail", "s", CFrame.new(c), Vector3.new(0.46, 0.46, 0.46) * t)
		A.tailTip = c
	elseif kind == "fluffy" then
		if ctx.has.back_stripe then
			-- The skunk carries its broad brush upright, curling over the rump.
			local bend, crest, tip = P(0, 0.4, -0.73), P(0, 1.8, -0.86), P(0, 2.23, -0.19)
			Kit.seg(ctx, "Tail", "b", P(0, 0, 0.16), bend, 0.53 * t)
			Kit.seg(ctx, "Tail", "b", bend, crest, 0.88 * t)
			Kit.seg(ctx, "Tail", "s", crest, tip, 0.69 * t)
			A.tailTip = tip
		elseif ctx.has.leaf_tail then
			-- Long trailing brush with a kicked-up tip, leaving room for the fern.
			local bend, tip = P(0, -0.08, -1.09), P(0, 0.63, -2.14)
			Kit.seg(ctx, "Tail", "b", P(0, 0, 0.12), bend, 0.54 * t)
			Kit.seg(ctx, "Tail", "b", bend, tip, 0.83 * t)
			Kit.box(ctx, "TailTip", "s", CFrame.new(tip), Vector3.new(0.57, 0.57, 0.57) * t)
			A.tailTip = tip
		elseif ctx.has.fluff_collar then
			-- Sweep the brush up past the flank to a broad snowy tip.
			local bend = P(0.28, 0.02, -0.78)
			local fan = P(1.04, 0.43, -1.3521)
			local tip = P(1.75, 1.16, -1.42)
			Kit.oneSided("tail_side", {
				Kit.seg(ctx, "Tail", "b", P(0, -0.18, 0.22), bend, 0.54 * t),
				Kit.seg(ctx, "Tail", "b", bend, fan, 0.93 * t),
				Kit.seg(ctx, "Tail", "s", fan, tip, 0.76 * t),
				Kit.box(ctx, "TailTip", "s", CFrame.new(tip) * R(0, 0, -38), Vector3.new(0.48, 0.69, 0.55) * t),
			})
			A.tailTip = tip
		elseif mode == "sitter" then
			local c = P(0, 0.12, -0.22)
			Kit.mass(ctx, "Tail", "s", CFrame.new(c), Vector3.new(0.82, 0.78, 0.78) * t)
			A.tailTip = c
		else
			-- The unicorn's long plume falls behind its hocks.
			local rise = if ctx.speciesId == "halo_unicorn" then -1 else 1
			Kit.seg(ctx, "Tail", "b", base, P(0, rise * 0.55, -0.6), 0.48 * t)
			Kit.seg(ctx, "Tail", "b", P(0, rise * 0.45, -0.5), P(0, rise * 1.15, -0.95), 0.74 * t)
			local tip = P(0, rise * 1.3, -1.08)
			Kit.box(ctx, "TailTip", "s", CFrame.new(tip) * B.Rotation, Vector3.new(0.5, 0.5, 0.5) * t)
			A.tailTip = tip
		end
	elseif kind == "curl" then
		if ctx.has.held_acorn then
			-- Curl the squirrel's plume out to its right so it clears the ears in the card view.
			local pts = {
				P(0, 0.25, 0.23),
				P(0.91, 0.43, -0.76),
				P(1.29, 1.31, -1.06),
				P(1.61, 2.32, -0.94),
				P(1.39, 2.94, -0.6),
				P(0.89, 2.81, -0.45),
			}
			Kit.oneSided("tail_side", Kit.chain(ctx, "Tail", "b", pts, 0.65 * t, 0.78 * t))
			A.tailTip = pts[#pts]
		elseif mode == "sitter" then
			-- The broad first link needs to clear the step under the seated rump.
			local pts = { P(0, 0.2, 0.09), P(0, 0.3, -0.75), P(0, 1.2, -0.95), P(0, 1.85, -0.5), P(0, 1.75, 0.0) }
			Kit.chain(ctx, "Tail", "b", pts, 0.56 * t, 0.46 * t)
			A.tailTip = pts[#pts]
		elseif mode == "ground" then
			local pts = { base, G(0.05, lowY, -0.8), G(0.6, 0.17, -1.3), G(1.0, 0.17, -0.9), G(0.75, 0.17, -0.5) }
			Kit.oneSided("tail_side", Kit.chain(ctx, "Tail", "b", pts, 0.32 * t, 0.22 * t))
			A.tailTip = pts[#pts]
		else
			local pts = { base, P(0, 0.2, -0.45), P(0, 0.65, -0.6), P(0, 0.8, -0.3) }
			Kit.chain(ctx, "Tail", "b", pts, 0.24 * t, 0.2 * t)
			A.tailTip = pts[#pts]
		end
	elseif kind == "curl_long" then
		-- Curl the monkey's long tail around one side, clear of the seated body.
		local pts = {
			base,
			P(0, 0.3, -0.9),
			P(1.07, 1.2, -1.35),
			P(1.29, 2.1, -1.25),
			P(0.83, 2.55, -0.88),
			P(0.48, 2.14, -0.61),
		}
		Kit.oneSided("tail_side", Kit.chain(ctx, "Tail", "b", pts, 0.3 * t, 0.24 * t))
		A.tailTip = pts[#pts]
	elseif kind == "long" then
		local pts: { Vector3 }
		if ctx.speciesId == "longsnout" then
			-- A muscular base tapers down to the ground behind the hind feet.
			pts = { P(0, -0.17, 0), P(0, -0.61, -0.83), G(0.7, 0.31, -1.64) }
			Kit.oneSided("tail_side", Kit.chain(ctx, "Tail", "b", pts, 0.54 * t, 0.28 * t))
		elseif ctx.speciesId == "quarry_shrew" then
			pts = { base, P(0, 0.06, -0.66), P(0.45, 0.59, -1.27), P(0.72, 1.16, -1.75) }
			Kit.oneSided("tail_side", Kit.chain(ctx, "Tail", "s", pts, 0.23 * t, 0.14 * t))
		elseif ctx.speciesId == "ember_salamander" then
			-- A swimming rudder that curls up at the end, fading to a hot coal.
			-- The third joint sets the original horizontal reach, including segment padding.
			-- Keep the root shallow so the 5-star tail still fits the low rump.
			pts = { base, P(0, -0.16, -0.86), P(0, 0.02, -1.46), P(0, 0.56, -1.88649), P(0, 1.06, -1.78) }
			Kit.seg(ctx, "Tail", "b", pts[1], pts[2], 0.34 * t, nil, nil, 0.46 * t)
			Kit.seg(ctx, "Tail", "b", pts[2], pts[3], 0.56 * t, nil, nil, 0.32 * t)
			Kit.seg(ctx, "Tail", Kit.C.flameO, pts[3], pts[4], 0.24 * t, nil, nil, 0.49 * t)
			Kit.seg(ctx, "Tail", Kit.C.flameY, pts[4], pts[5], 0.18 * t, "neon", nil, 0.26 * t)
		elseif ctx.speciesId == "ripple_otter" then
			-- A muscular swimming tail sweeps to the side and tapers into a low rudder.
			-- Tip thickness preserves the old sloping tip's rear extent after segment padding.
			pts = { base, P(0.25, -0.34, -0.48), P(0.64, -0.64, -0.93), P(0.64, -0.64, -1.75) }
			Kit.oneSided("tail_side", Kit.chain(ctx, "Tail", "b", pts, 0.78 * t, 0.472635 * t))
		elseif mode == "ground" then
			-- Carry the lantern outside the shoulder without moving its tail root.
			local offset = if ctx.speciesId == "lantern_salamander" then 0.56 else 0.3
			pts = { base, G(0, lowY, -1.0), G(offset, 0.17, -2.0) }
			Kit.oneSided("tail_side", Kit.chain(ctx, "Tail", "b", pts, 0.52 * t, 0.28 * t))
		elseif mode == "sitter" then
			pts = { base, G(0.15, 0.17, -0.85), G(0.85, 0.15, -1.15) }
			Kit.oneSided("tail_side", Kit.chain(ctx, "Tail", "b", pts, 0.32 * t, 0.24 * t))
		else
			pts = { base, P(0, -0.25, -0.9), P(0, 0.15, -1.75) }
			Kit.chain(ctx, "Tail", "b", pts, 0.32 * t, 0.24 * t)
		end
		A.tailTip = pts[#pts]
	elseif kind == "whip" then
		local tufted = mode == "air" and (tonumber(ctx.p.bw) or 1) >= 1.2
		if tufted then
			local tip = P(0, -0.75, -1.1)
			Kit.seg(ctx, "Tail", "b", base, tip, 0.14 * t)
			Kit.box(ctx, "TailTuft", "a", CFrame.new(tip) * B.Rotation, Vector3.new(0.3, 0.42, 0.3) * t)
			A.tailTip = tip
		else
			local pts = { base, G(0, math.max(0.14, base.Y * 0.3), -0.9), G(0.55, 0.12, -1.6) }
			Kit.oneSided("tail_side", Kit.chain(ctx, "Tail", "a", pts, 0.15 * t, 0.12 * t))
			A.tailTip = pts[#pts]
		end
	elseif kind == "paddle" then
		-- a dark flat paddle growing out of the lower back, tilted up 12 degrees as it trails
		local root = A.body * Vector3.new(0, -A.bodySize.Y * 0.3, A.bodySize.Z * 0.5)
		local paint = ctx.pal.b:Lerp(Color3.new(0, 0, 0), 0.3)
		if mode == "air" then
			-- A beaver braces to slap the water. A narrow hinge keeps the root inside the
			-- rump at full growth while the raised blade shows beside it on the card.
			local hinge = A.body * Vector3.new(0, -A.bodySize.Y * 0.19, A.bodySize.Z * 0.5 - 0.06 * t)
			local start = hinge - A.body.LookVector * 0.4 * t
			local a = math.rad(36)
			local back = (-A.body.LookVector * math.cos(a) + A.body.RightVector * math.sin(a) + A.body.UpVector * 1.14).Unit
			local len, w = 1.51 * t, 1.11 * t
			local finish = start + back * len
			Kit.oneSided("tail_side", {
				Kit.seg(ctx, "Tail", paint, hinge, start, 0.29 * t),
				Kit.box(
					ctx,
					"Tail",
					paint,
					Kit.alongY((start + finish) / 2, back, A.body.UpVector) * R(0, -14, 0),
					Vector3.new(w, len, 0.26 * t)
				),
			})
			A.tailTip = finish
			return
		end
		local tilt = math.rad(12)
		local back = (-A.body.LookVector * math.cos(tilt) + Vector3.yAxis * math.sin(tilt)).Unit
		local c = root + back * (0.5 * t)
		Kit.box(ctx, "Tail", paint, Kit.alongY(c, back, A.body.UpVector), Vector3.new(0.86, 1.2, 0.18) * t)
		A.tailTip = c + back * (0.6 * t)
	elseif kind == "thick" then
		-- a pangolin's broad tail (blind re-check 3, 2026-12-05: a bent chain with scale wedges on it
		-- read as a cluster of poking wedges): one thick bar sloping gently back from the rump, then a
		-- tip that tapers to the end (a wedge whose square end meets the bar), straight behind the
		-- body; its lowest edge stays above the belly (likeness re-check 2026-12-04: a tip on the
		-- ground showed from the front between the forelegs as a dark wedge under the body)
		local mid = G(0, math.max(0.55, base.Y * 0.74), -1.83)
		local dir = (mid - base).Unit
		local d = 0.66 * t
		Kit.seg(ctx, "Tail", "b", base, mid, d)
		local len = 0.9 * t
		local up = (Vector3.yAxis - dir * dir.Y).Unit
		local at = mid + dir * (len / 2 + 0.08 * d)
		Kit.wedge(ctx, "TailTip", "b", CFrame.fromMatrix(at, up:Cross(-dir), up, -dir), Vector3.new(d, d, len))
		A.tailTip = mid + dir * len
	elseif kind == "ringed" then
		local pts = { P(0, 0.15, 0.08), P(0, 0.25, -0.5), P(0, 0.65, -0.95), P(0, 1.15, -1.2), P(0, 1.65, -1.2) }
		for i = 1, 4 do
			Kit.seg(ctx, "Tail", if i % 2 == 1 then "b" else "a", pts[i], pts[i + 1], (0.5 - i * 0.03) * t)
		end
		A.tailTip = pts[5]
	elseif kind == "flame" then
		Kit.seg(ctx, "TailFlame", Kit.C.flameO, base, P(0, -0.2, -1.1), 0.5 * t, "neon")
		Kit.pair(function(s: number)
			Kit.seg(ctx, "TailFlame", Kit.C.flameY, P(0, 0.05, -0.4), P(s * 0.35, -0.38, -1.5), 0.34 * t, "neon")
		end)
		A.tailTip = P(0, -0.3, -1.5)
	elseif kind == "fin" then
		local mid = G(0, math.max(0.28, base.Y * 0.6), -1.0)
		local tip = G(0, 0.24, -1.9)
		-- A flat salamander needs a flattened tail too. Keep the width and
		-- fin silhouette, and fit the root's height inside the rump.
		if 0.48 * t > A.bodySize.Y then
			local depth = 0.73 * A.bodySize.Y
			Kit.plate(ctx, "Tail", "b", base, mid, Vector3.yAxis, 0.48 * t, depth)
			Kit.plate(ctx, "Tail", "b", mid, tip, Vector3.yAxis, 0.3 * t, depth * 0.8)
		else
			Kit.chain(ctx, "Tail", "b", { base, mid, tip }, 0.48 * t, 0.3 * t)
		end
		Kit.plate(
			ctx,
			"TailFin",
			"s",
			base + V(0, 0.12 * t, -0.2 * t),
			tip + V(0, 0.18 * t, -0.25 * t),
			Vector3.xAxis,
			0.56 * t,
			0.1 * t
		)
		A.tailTip = tip
	elseif kind == "spiral" then
		local r = math.clamp((base.Y - 0.2) / (1.0 * t), 0.35, 1)
		local pts = {
			base,
			P(0, 0.05, -0.65),
			P(0, -0.55 * r, -1.1),
			P(0, -1.0 * r, -0.82),
			P(0, -0.95 * r, -0.42),
			P(0, -0.62 * r, -0.5),
		}
		Kit.chain(ctx, "Tail", "b", pts, 0.4 * t, 0.24 * t)
		A.tailTip = pts[#pts]
	elseif kind == "fan" then
		-- the side feathers start further back, so their roots stop at the centre line instead of
		-- crossing under the middle feather (Codex pet review 2026-12-10); the tips stay where they were
		local function feather(yaw: number)
			local back, len = if yaw == 0 then 0.55 else 0.7, if yaw == 0 then 0.95 else 0.72
			local cf = B * R(25, yaw, 0) * T(0, 0, -back * t)
			Kit.box(ctx, "TailFeather", "b", cf, Vector3.new(0.36, 0.1 + math.abs(yaw) / 700, len) * t)
		end
		feather(0)
		Kit.pair(function(s: number)
			feather(s * 28)
		end)
		A.tailTip = P(0, 0.4, -0.95)
	elseif kind == "blade" then
		-- a newt's tail (likeness review 2026-12-04: a narrow stick dropping to the ground read as a
		-- lizard's): flattened side to side into a tall blade swept to one side, its
		-- lower edge clear of the ground, narrowing to a point
		local h0 = math.max(0.4 * t, base.Y)
		local pts = { base, G(-0.78, h0 * 0.96, -0.9), G(-0.78, h0 * 0.9, -1.7) }
		local w = { 0.66 * t, 0.5 * t }
		local blade = {}
		for i = 1, 2 do
			blade[i] = Kit.plate(
				ctx,
				"Tail",
				"b",
				pts[i],
				pts[i + 1],
				Vector3.xAxis,
				math.min(w[i], 2 * pts[i + 1].Y - 0.1),
				0.16 * t
			)
		end
		local back = (pts[3] - pts[2]).Unit
		local len = 0.7 * t
		local hTip = math.min(w[2], 2 * pts[3].Y - 0.1)
		-- the tip: a wedge whose square end meets the blade and whose slope runs down to the point
		blade[3] = Kit.wedge(
			ctx,
			"TailTip",
			"a",
			CFrame.lookAt(pts[3] + back * (len / 2 - 0.04), pts[3] + back * len),
			Vector3.new(0.16 * t, hTip, len)
		)
		Kit.oneSided("tail_side", blade)
		A.tailTip = pts[3] + back * len
	elseif kind == "taper" then
		-- an armoured tail: thick at the rump, ringed, tapering to a point just off the ground
		local pts = { base, G(0, math.max(0.3, base.Y * 0.62), -0.75), G(0, 0.24, -1.45), G(0, 0.16, -2.05) }
		for i = 1, 3 do
			Kit.seg(ctx, "Tail", if i % 2 == 1 then "b" else "a", pts[i], pts[i + 1], (0.62 - 0.17 * i) * t)
		end
		A.tailTip = pts[4]
	elseif kind == "brush" then
		-- The marten carries its brush high for balance.
		local pts = if ctx.speciesId == "pine_marten"
			then { base, P(0, 0.45, -0.7), P(0, 0.64, -1.55), P(0, 0.62, -2.2) }
			else { base, P(0, -0.12, -0.7), P(0, -0.3, -1.55), P(0, -0.32, -2.2) }
		local d = { 0.5, 0.78, 0.46 }
		for i = 1, 3 do
			Kit.seg(ctx, "Tail", "b", pts[i], pts[i + 1], d[i] * t)
		end
		A.tailTip = pts[4]
	elseif kind == "glider" then
		-- a sugar glider's long tail held straight out behind the rump (blind re-check 3, 2026-12-05:
		-- a bushy tail's thick middle segment read as a sleeve and a dark cube on the end as a cap):
		-- one straight bar, then a dark tip that tapers to the end (a wedge whose square end meets the
		-- bar and whose slope runs down to the point)
		local tip = P(0, -0.22, -1.55)
		local dir = (tip - base).Unit
		local d = 0.5 * t
		Kit.seg(ctx, "Tail", "b", base, tip, d)
		local len = 0.75 * t
		local up = (Vector3.yAxis - dir * dir.Y).Unit
		local at = tip + dir * (len / 2 + 0.06 * t)
		Kit.wedge(ctx, "TailTip", "a", CFrame.fromMatrix(at, up:Cross(-dir), up, -dir), Vector3.new(d, d, len))
		A.tailTip = tip + dir * len
	elseif kind == "cat" then
		-- a big cat's tail: as long as the torso, thick, hanging low in a shallow curve with the tip
		-- turned up
		-- The puma holds its long tail up in a gentle hook for balance.
		local pts = if ctx.speciesId == "midnight_puma"
			then { base, P(0, -0.12, -0.75), P(0, 0.48, -1.6), P(0, 0.61, -2.4) }
			else { base, P(0, -0.42, -0.75), P(0, -0.85, -1.6), P(0, -0.72, -2.4) }
		local d = { 0.44, 0.4, 0.36 }
		for i = 1, 3 do
			Kit.seg(ctx, "Tail", "b", pts[i], pts[i + 1], d[i] * t)
		end
		A.tailTip = pts[4]
	elseif kind == "prehensile" then
		-- a long bare tail curling up at the end round an open loop (an opossum's)
		local pts = {
			base,
			P(0.18, -0.35, -0.97),
			P(0.44, -0.49, -1.96),
			P(0.49, 0.45, -2.323),
			P(-0.07, 0.75, -1.71),
			P(-0.32, 0.28, -1.32),
		}
		Kit.oneSided("tail_side", Kit.chain(ctx, "Tail", "a", pts, 0.31 * t, 0.21 * t))
		A.tailTip = pts[6]
	else
		error(`PetBuilder: unknown tail "{kind}"`)
	end
end

-- eyes ------------------------------------------------------------------------------------------

local GLOW_EYE = Color3.fromHex("#D6FF6A")
-- a closed eye of an eyeless pet (the pale cavefish): deep rose, 3.5:1 on its pale pink face (Codex
-- pet review 2026-12-10: the old pale pink #F6DDE6 squares stood at 1.05:1 and the face vanished)
Features.BLIND_EYE = Color3.fromHex("#B8506E")

-- how far an eye's front stands out of the face, and its frame and highlight
local EYE_PROUD = 0.08
local RIM_PROUD = 0.035
local SHINE_PROUD = 0.125

-- eye width as a share of its height (a tall rectangle)
Features.EYE_W = 0.78

-- One eye on a face: `cf` sits on the face with -Z looking out of it; `d` is the eye's height;
-- `inward` (optional) points from the eye towards the face's centre line. The eye keeps its drawn
-- outline: where the z-fight guard would grow it (an edge flush with a face patch or a body step),
-- it moves by a hair instead (`Kit.snug`), its frame with it, and `A.eyes` records where it really
-- sits. A frame may still be grown by the guard (a top edge on the head's top step) unless the species
-- sets `ctx.flags.eyeFrameSnug`; doing that for every species shifted the marks and mouths built after
-- the eyes.
function Features.eye(ctx: Ctx, A: Anatomy, cf: CFrame, d: number, bg: Color3, inward: Vector3?)
	local style = ctx.flags.eyeStyle
	local depth = math.max(0.12 * d, 0.1)
	local w = Features.EYE_W * d
	local function at(x: number, y: number, front: number, deep: number): CFrame
		return cf * CFrame.new(x, y, -(front - deep / 2))
	end
	local part: BasePart
	if style == "glow" then
		local size = Vector3.new(w * 1.1, d, depth)
		cf *= Kit.snug(ctx, { { cf = at(0, 0, EYE_PROUD, depth), size = size } }, inward)
		part = Kit.box(ctx, "Eye", GLOW_EYE, at(0, 0, EYE_PROUD, depth), size, "neon")
		Kit.box(ctx, "Pupil", "eye", at(0, -0.02 * d, SHINE_PROUD, 0.07), Vector3.new(0.2 * d, 0.74 * d, 0.07))
	elseif style == "blind" then
		-- a closed, smiling eye (an arch: a bar over two short ends), no shine; "mark" keeps it in
		-- every variant
		local curved = ctx.flags.smilingLids == true
		local bw, bar = if curved then 0.61 * d else 0.92 * d, if curved then 0.17 * d else 0.26 * d
		local leg = 0.24 * d
		part = Kit.box(
			ctx,
			"Eye",
			Features.BLIND_EYE,
			at(0, 0.12 * d, EYE_PROUD, depth),
			Vector3.new(bw, bar, depth),
			"mark"
		)
		for _, s in { -1, 1 } do
			Kit.box(
				ctx,
				"EyeLid",
				Features.BLIND_EYE,
				if curved
					then at(s * 0.415 * d, 0.025 * d, EYE_PROUD - 0.012, depth) * R(0, 0, -s * 30)
					else at(s * (bw - leg) / 2, 0.12 * d - bar / 2 - 0.13 * d, EYE_PROUD, depth),
				if curved then Vector3.new(d * 0.40, bar, depth) else Vector3.new(leg, 0.26 * d, depth),
				"mark"
			)
		end
	else
		local ring = ctx.flags.eyeRim
		local rimSize: Vector3?, rimColor: Color3?, rimFinish: Kit.Finish = nil, nil, nil
		if ring ~= nil then
			-- a coloured ring round the eye set by an fx (the owlbear's eclipse corona): wider than
			-- the cream frame so it reads as a ring; `eyeRimGrow` sets its width round the eye
			local g = tonumber(ctx.flags.eyeRimGrow) or 0.44
			rimSize, rimColor, rimFinish =
				Vector3.new(w + g * d, (1 + g * 0.82) * d, depth), ring, ctx.flags.eyeRimFinish
		elseif Kit.lum(bg) < 0.3 then
			-- a cream square frame behind the eye (it stands proud of the face, the eye in front of it)
			rimSize = Vector3.new(w + 0.28 * d, 1.24 * d, depth)
			rimColor = if Kit.lum(ctx.pal.s) > 0.55 then ctx.pal.s else Kit.C.rim
		end
		local eyeSize = Vector3.new(w, d, depth)
		local snugged = { { cf = at(0, 0, EYE_PROUD, depth), size = eyeSize } }
		-- `eyeFrameSnug`: the frame is kept as drawn too, so its border stays even all round (Codex
		-- blind eye review 2026-12-10: frames the guard grew on one side read lopsided); where no
		-- spot keeps both, the eye alone
		if rimSize and ctx.flags.eyeFrameSnug then
			table.insert(snugged, { cf = at(0, 0, RIM_PROUD, depth), size = rimSize })
		end
		local off, found = Kit.snug(ctx, snugged, inward)
		if not found and #snugged > 1 then
			off = Kit.snug(ctx, { snugged[1] }, inward)
		end
		cf *= off
		if rimSize and rimColor then
			Kit.box(ctx, "EyeRim", rimColor, at(0, 0, RIM_PROUD, depth), rimSize, rimFinish)
		end
		local look = PetEyes[ctx.speciesId]
		part = Kit.box(ctx, "Eye", "eye", at(0, 0, EYE_PROUD, depth), eyeSize)
		if look then
			part.Color = look.color -- keep the shared ink used for noses and smiles
		end
		-- both highlights on the same side: one light, as drawn eyes have it. Up and out by 0.15 and
		-- 0.2 of the eye height, but on a small eye its sides stay more than FLUSH inside the eye's
		-- (the z-fight guard grew a highlight that close out past the eye's edge)
		local glint = if look then look.glint else Vector2.new(0.30, 0.30)
		local sx = math.min(0.15 * d, (w - glint.X * d) / 2 - Kit.FLUSH - 0.0001)
		local sy = math.min(0.2 * d, (1 - glint.Y) * d / 2 - Kit.FLUSH - 0.0001)
		Kit.oneSided("one_light", {
			Kit.box(ctx, "EyeShine", "shine", at(sx, sy, SHINE_PROUD, 0.07), Vector3.new(glint.X, glint.Y, 0.07) * d),
		})
	end
	table.insert(A.eyes, { cf = cf, d = d, part = part })
end

-- Eye frames on the front of a box head (cf, size): `spread` sets the distance from the middle as a
-- share of the half width (side eyes sit near the outer edges), `y` the height as a share of the
-- half height; "top" puts them on the top face, looking up. `d` is the eye height, so the eyes stay
-- on the face and apart; `floor` is the head-local top of the snout, which the eyes stay above.
function Features.eyeFrames(
	H: CFrame,
	S: Vector3,
	mode: string,
	spread: number,
	y: number,
	d: number?,
	floor: number?,
	ceiling: number?
): { CFrame }
	local h = S / 2
	local c = Kit.stepOf(S)
	local dd = d or 0.32 * math.min(S.X, S.Y)
	local half = Features.EYE_W * dd / 2 + 0.06
	local out = {}
	Kit.pair(function(s: number)
		if mode == "top" then
			local x = math.clamp(spread * h.X * 1.2, half, math.max(h.X - c - half, half))
			local p = H * Vector3.new(s * x, h.Y, -0.18 * h.Z)
			table.insert(out, Kit.facing(p, H.UpVector, H.LookVector))
			return
		end
		local want = if mode == "side" then 0.68 * h.X else spread * h.X * 1.2
		local x = math.clamp(want, half, math.max(h.X - half, half))
		-- above the snout (and the cream frame clear of it), under the head's top step or a hat
		local lim = math.max(h.Y - c - dd * 0.62, 0)
		local yMax = if ceiling then math.clamp(ceiling - dd * 0.62, -lim, lim) else lim
		local yy = math.clamp(math.max(y * h.Y, (floor or -math.huge) + 0.62 * dd + 0.03), -lim, yMax)
		local p = H * Vector3.new(s * x, yy, -h.Z)
		table.insert(out, Kit.facing(p, H.LookVector, H.UpVector))
	end)
	return out
end

function Features.eyes(ctx: Ctx, A: Anatomy)
	local H, S = A.head, A.headSize
	local d, frames = Features.eyePlan(ctx, A)
	if A.eyeMode ~= "fixed" then
		-- a plan without a Head part (fish, whales, crabs, rays, octopus) draws its eyes on a virtual
		-- head: seat each eye on the real front face in front of it
		if ctx.model:FindFirstChild("Head") == nil and A.eyeMode ~= "top" then
			local shells = Kit.shells(ctx, { "Body", "Belly" })
			for i, cf in frames do
				local inside = cf.Position - H.LookVector * (S.Z / 2)
				local p, n = Kit.exit(shells, inside, H.LookVector)
				if p and n then
					frames[i] = Kit.facing(p, n, H.UpVector)
				end
			end
		end
	end
	local bg = ctx.flags.eyeBg or ctx.pal.b
	local stalk = tonumber(ctx.flags.eyeStalk) or 0
	-- face patches (fx shape stage) stand on the head surface; lift the eyes out in front of them
	local lift = tonumber(ctx.flags.eyeLift) or 0
	for _, cf in frames do
		local at = cf * CFrame.new(0, 0, -lift)
		if stalk > 0 then
			-- eyes on stalks: a bar grows up out of the head (its foot buried) to a cream cube, the
			-- eye on the cube's front face
			-- the eye's top and bottom stay more than FLUSH inside the cube (on a small eye the z-fight
			-- guard grew a dark eye out past the cream cube)
			local ball = math.max(d * 1.2, d + 0.07)
			local foot = at.Position - H.LookVector * (ball * 0.4)
			local top = foot + Vector3.new(0, stalk + d * 0.3, 0)
			Kit.seg(ctx, "EyeStalk", "b", foot - Vector3.yAxis * 0.1, top, 0.15 * stalk + 0.05)
			Kit.box(ctx, "EyeBall", Kit.C.rim, CFrame.new(top) * H.Rotation, Vector3.new(ball, ball, ball))
			at = Kit.facing(top + H.LookVector * (ball / 2), H.LookVector, Vector3.yAxis)
			bg = Kit.C.rim
		end
		Features.eye(ctx, A, at, d, bg, H.Position - at.Position)
	end
end

-- A blocky smile on the front of the face (the top face for a plan whose eyes look up): a dark bar
-- with a short upturned nub at each end, each stroke on the outermost face in front of it (the
-- Head; the Body or Belly when the plan's head is virtual) and standing 0.04 proud. `w` is the
-- wanted width, `y` the height as a share of the head half height (on a top face: towards the back
-- as a share of the half length), `reach` caps the half-width as a share of the head half width.
-- Returns the strokes and the centre point and normal of the smile.
function Features.smile(
	ctx: Ctx,
	A: Anatomy,
	name: string,
	paint: Kit.Paint,
	w: number,
	y: number?,
	reach: number?,
	finish: Kit.Finish
): ({ BasePart }, Vector3, Vector3)
	local H, S = A.head, A.headSize
	local h = S / 2
	local c = Kit.stepOf(S)
	local top = A.eyeMode == "top"
	-- the face's normal and its "up" (towards the eyes)
	local nrm = if top then H.UpVector else H.LookVector
	local upv = if top then -H.LookVector else H.UpVector
	local reachN = if top then h.Y else h.Z
	local half = math.min(w / 2, h.X * (reach or 0.55))
	local stroke = math.clamp(half * 0.22, 0.07, 0.13)
	local depth = math.max(stroke, 0.09)
	local yMax = math.max((if top then h.Z else h.Y) - c - stroke * 2, 0)
	local y0 = math.clamp((y or -0.42) * (if top then h.Z else h.Y), -yMax, yMax)
	local hosts = Kit.shells(ctx, { "Head", "Body", "Belly" })
	-- the face point (and outward normal) in front of the head-plane point (x, yy)
	local function face(x: number, yy: number): (Vector3, Vector3)
		local origin = H.Position + H.RightVector * x + upv * yy
		local p, n = Kit.exit(hosts, origin, nrm)
		if p and n then
			return p, n
		end
		return origin + nrm * reachN, nrm
	end
	local function stroke3(x: number, yy: number, sx: number, sy: number): BasePart
		local p, n = face(x, yy)
		local cf = Kit.facing(p - n * (depth / 2 - 0.04), n, upv)
		return Kit.box(ctx, name, paint, cf, Vector3.new(sx, sy, depth), finish)
	end
	local out = {}
	table.insert(out, stroke3(0, y0, 2 * (half - stroke), stroke))
	Kit.pair(function(s: number)
		table.insert(out, stroke3(s * (half - stroke / 2), y0 + stroke * 0.5, stroke, stroke * 2))
	end)
	local pc, nc = face(0, y0)
	return out, pc, nc
end

-- `ctx.flags.mouthPaint`: a light mouth on a dark face (default the eye colour)
function Features.mouth(ctx: Ctx, A: Anatomy, w: number, y: number?)
	Features.smile(ctx, A, "Mouth", ctx.flags.mouthPaint or "eye", w, y)
end

return Features
