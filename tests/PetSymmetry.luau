--!strict
-- Left-right mirror check for built pet models (owner report 2026-12-04: the hootlet's face disc
-- plates and the beaver's legs were not mirrored). Used by tests/PetBuilder.spec and the offline
-- pet audit (tools/pet-audit/export.luau). Pure: it reads parts only.
--
-- The mirror plane is the Head's left-right centre plane (the Body's when the plan has no Head
-- part): a pet is built about x = 0 facing -Z, with its head on the centre line (a serpent's body
-- winds behind it).
-- Every part must have a partner across it (itself when it sits on the plane): the mirrored
-- position, the same shape, size, colour, material, transparency and reflectance, and the mirrored
-- orientation (a box may match with its axes in any order of equal size; a wedge only with its
-- slope mirrored), all within a small tolerance times the model's scale.

local PetSymmetry = {}

export type Miss = {
	part: string, -- part name
	base: string, -- part name without the numeric suffix
	reason: string,
}

-- Why a part may be one-sided on purpose. The builder marks such a part with the attribute
-- `OneSided` (Kit.oneSided) set to one of these keys; the check skips it. Keep this list short:
-- anything else that is not mirrored is a bug.
PetSymmetry.ONE_SIDED = {
	satchel = "a courier wears her satchel on one hip",
	swept_quiff = "Princess Boris combs his hair in a single sweep to one side",
	side_braid = "a princess wears a braid over one shoulder",
	one_light = "a highlight (EyeShine, PearlShine) faces one light, so both sit on the same side",
	tail_side = "a tail resting on the ground, curled round a sitter or swinging lies to one side; what grows on its tip follows it",
	winding_body = "a serpent's body winds side to side behind its centred head; what grows on the segments follows them",
	scarf_knot = "a scarf is tied with its end hanging to one side",
	drift = "dream bubbles and smoke drift up to one side",
	crescent = "a crescent moon opens to one side (one turned up reads as a smile or a crown)",
	orbit = "an orrery's planets sit at different places on their orbits (on the centre line they stacked under its sun)",
} :: { [string]: string }

PetSymmetry.ATTRIBUTE = "OneSided"

-- tolerances at scale 1 (studs, cosine)
PetSymmetry.POS_TOL = 0.012
PetSymmetry.SIZE_TOL = 0.012
PetSymmetry.COS_TOL = 0.9995
PetSymmetry.COLOR_TOL = 2 / 255

local function baseName(name: string): string
	return (string.gsub(name, "%d+$", ""))
end

type Desc = {
	part: BasePart,
	pos: Vector3,
	axes: { Vector3 },
	size: Vector3,
	wedge: boolean,
}

local function sizeAt(v: Vector3, i: number): number
	return if i == 1 then v.X elseif i == 2 then v.Y else v.Z
end

local function shapeOf(part: BasePart): Enum.PartType?
	return if part:IsA("Part") then part.Shape else nil
end

local function describe(frame: CFrame, part: BasePart): Desc
	local cf = frame:ToObjectSpace(part.CFrame)
	return {
		part = part,
		pos = cf.Position,
		axes = { cf.XVector, cf.YVector, cf.ZVector },
		size = part.Size,
		wedge = shapeOf(part) == Enum.PartType.Wedge,
	}
end

local function flip(v: Vector3): Vector3
	return Vector3.new(-v.X, v.Y, v.Z)
end

local function sameLook(a: BasePart, b: BasePart): boolean
	local ca, cb = a.Color, b.Color
	return shapeOf(a) == shapeOf(b)
		and a.Material == b.Material
		and math.abs(ca.R - cb.R) <= PetSymmetry.COLOR_TOL
		and math.abs(ca.G - cb.G) <= PetSymmetry.COLOR_TOL
		and math.abs(ca.B - cb.B) <= PetSymmetry.COLOR_TOL
		and math.abs(a.Transparency - b.Transparency) < 1e-3
		and math.abs(a.Reflectance - b.Reflectance) < 1e-3
end

-- does `q` sit where the mirror image of `p` would be
local function mirrors(p: Desc, q: Desc, posTol: number, tol: number): boolean
	if (q.pos - flip(p.pos)).Magnitude > posTol then
		return false
	end
	if p.wedge then
		-- a wedge is only symmetric about its own X: Y and Z mirror with their signs, X either way
		for i = 1, 3 do
			local m = flip(p.axes[i])
			local d = q.axes[i]:Dot(m)
			local ok = if i == 1 then math.abs(d) > PetSymmetry.COS_TOL else d > PetSymmetry.COS_TOL
			if not ok or math.abs(sizeAt(q.size, i) - sizeAt(p.size, i)) > tol then
				return false
			end
		end
		return true
	end
	-- a box: every mirrored axis lines up with an axis of `q` of the same length
	local used = { false, false, false }
	for i = 1, 3 do
		local m = flip(p.axes[i])
		local found = false
		for j = 1, 3 do
			if
				not used[j]
				and math.abs(q.axes[j]:Dot(m)) > PetSymmetry.COS_TOL
				and math.abs(sizeAt(q.size, j) - sizeAt(p.size, i)) <= tol
			then
				used[j] = true
				found = true
				break
			end
		end
		if not found then
			return false
		end
	end
	return true
end

-- The parts of `model` (built at overall scale `scale`: PetBuilder scale times the recipe scale)
-- that have no mirror partner, except the ONE_SIDED ones. Empty when the pet is symmetric.
function PetSymmetry.check(model: Model, scale: number): { Miss }
	local body = model:FindFirstChild("Body") :: BasePart?
	assert(body, "PetSymmetry: no Body")
	local pivot = body.CFrame * body.PivotOffset -- the model pivot (PrimaryPart is Body)
	local right = pivot.RightVector
	local centre = (model:FindFirstChild("Head") or body) :: BasePart
	local origin = pivot.Position + right * (centre.CFrame.Position - pivot.Position):Dot(right)
	local frame = CFrame.fromMatrix(origin, right, pivot.UpVector)
	local descs: { Desc } = {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(descs, describe(frame, d))
		end
	end
	local tol = PetSymmetry.SIZE_TOL * scale
	local posTol = PetSymmetry.POS_TOL * scale
	local out: { Miss } = {}
	for _, p in descs do
		local base = baseName(p.part.Name)
		local why = p.part:GetAttribute(PetSymmetry.ATTRIBUTE)
		if why ~= nil then
			if type(why) ~= "string" or PetSymmetry.ONE_SIDED[why] == nil then
				table.insert(out, { part = p.part.Name, base = base, reason = `unknown OneSided "{tostring(why)}"` })
			end
			continue
		end
		local partner = false
		for _, q in descs do
			if sameLook(p.part, q.part) and mirrors(p, q, posTol, tol) then
				partner = true
				break
			end
		end
		if not partner then
			local side = if math.abs(p.pos.X) <= posTol then "centre part not symmetric" else "no mirrored partner"
			table.insert(out, { part = p.part.Name, base = base, reason = side })
		end
	end
	return out
end

-- one line per model: "a, b (centre part not symmetric), ..."
function PetSymmetry.describe(misses: { Miss }): string
	local bits = {}
	for _, m in misses do
		table.insert(bits, `{m.part} ({m.reason})`)
	end
	return table.concat(bits, ", ")
end

return PetSymmetry
