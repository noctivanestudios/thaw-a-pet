--!strict
-- The hand-made five-star forms (owner 2026-12-15): one Blender scene per species, exported by
-- tools/fivestar/build.py into FiveStarData (one module per rarity, one string per species). PetBuilder
-- turns the base build into a species' five-star form when the species has one and keeps the
-- procedural five-star path for the rest. A form lists every part of the pet: the base parts it keeps
-- as they are (the game keeps the base's own parts, so they stay exactly as in stars 1-4 on every
-- engine) and its new and reshaped parts, each with its colour, coat finish and role (so the variants
-- tint it as they tint the base), its motion group and the builder's wing marks.
--
-- Pet space before the recipe scale, origin at the base form's pivot; PetBuilder then measures the
-- bounds, sets the bottom-centre pivot and scales the model exactly as for a procedural form.
local Kit = require(script.Parent.Kit)

type Ctx = Kit.Ctx

export type PartSpec = {
	name: string,
	wedge: boolean,
	group: number,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	role: string, -- "b" | "s" | "a" | "eye" | "shine" | "fixed" (PetBuilder applyVariant)
	finish: string?, -- Kit finish: "neon", "mark", "solid", "glass", "shiny"
	neon: boolean,
	shadow: boolean,
	detached: boolean,
	inherited: boolean, -- a base part the form keeps as it is (geometry and coat)
	transparency: number,
	reflectance: number,
	rig: string?, -- Kit.RIG: "WingL" / "WingR" (a builder wing)
	oneSided: string?,
}

export type Group = { id: string, kind: string, parent: number, pivot: Vector3 }

export type Form = {
	species: string,
	rest: Vector3, -- the base form's size at the import (pet space, before the recipe scale)
	wings: { string }, -- builder wing groups whose pivots the model carries (RigWingL / RigWingR)
	groups: { Group },
	parts: { PartSpec },
}

local FiveStarForms = {}

-- part attribute: the scene's motion group (Logic/PetRig reads it as `set`)
FiveStarForms.RIG_SET = "RigSet"

local PAINT_OF: { [string]: string } = { b = "b", s = "s", a = "a", e = "eye", h = "shine", f = "fixed" }
local FINISH: { [string]: string } = { n = "neon", m = "mark", o = "solid", g = "glass", s = "shiny" }

local sources: { { [string]: string } } = {}
local data = script.Parent:FindFirstChild("FiveStarData")
for _, module in if data then data:GetChildren() else {} do
	if module:IsA("ModuleScript") then
		table.insert(sources, (require :: any)(module))
	end
end

local function textOf(speciesId: string): string?
	for _, list in sources do
		local text = list[speciesId]
		if text then
			return text
		end
	end
	return nil
end

local function numbers(field: string): { number }
	local out: { number } = {}
	for item in string.gmatch(field, "[^,]+") do
		local n = tonumber(item)
		assert(n, field)
		table.insert(out, n)
	end
	return out
end

local function v3(field: string): Vector3
	local n = numbers(field)
	assert(#n == 3, field)
	return Vector3.new(n[1], n[2], n[3])
end

local function fields(line: string): { string }
	local out = {}
	for item in string.gmatch(line .. "|", "([^|]*)|") do
		table.insert(out, item)
	end
	return out
end

local function decode(speciesId: string, text: string): Form
	local form: Form = { species = speciesId, rest = Vector3.one, wings = {}, groups = {}, parts = {} }
	local first = true
	for line in string.gmatch(text, "[^\n]+") do
		local f = fields(line)
		if first then
			first = false
			assert(f[1] == "1", `FiveStarForms: unknown format {f[1]} for {speciesId}`)
			form.rest = v3(f[2])
			for id in string.gmatch(f[3] or "", "[^,]+") do
				table.insert(form.wings, id)
			end
		elseif f[1] == "g" then
			table.insert(form.groups, { id = f[2], kind = f[3], parent = tonumber(f[4]) or 0, pivot = v3(f[5]) })
		else
			local at = v3(f[5])
			local turn = if f[6] ~= "" then v3(f[6]) else Vector3.zero
			local angle = turn.Magnitude
			local cframe = if angle > 1e-9 then CFrame.fromAxisAngle(turn / angle, angle) + at else CFrame.new(at)
			local flags = f[8]
			local finishKey = string.sub(flags, 2, 2)
			local transparency = tonumber(f[9] or "") or 0
			local reflectance = tonumber(f[10] or "") or 0
			table.insert(form.parts, {
				name = f[1],
				wedge = f[2] == "W",
				group = assert(tonumber(f[3]), line),
				size = v3(f[4]),
				cframe = cframe,
				color = if string.find(f[7], ",", 1, true)
					then Color3.new(table.unpack(numbers(f[7])))
					else Color3.fromHex(f[7]),
				role = PAINT_OF[string.sub(flags, 1, 1)] or "fixed",
				finish = FINISH[finishKey],
				neon = string.find(flags, "N", 1, true) ~= nil,
				shadow = string.find(flags, "x", 1, true) == nil,
				detached = string.find(flags, "d", 1, true) ~= nil,
				inherited = string.find(flags, "u", 1, true) ~= nil,
				transparency = transparency,
				reflectance = reflectance,
				rig = if f[11] and f[11] ~= "" then f[11] else nil,
				oneSided = if f[12] and f[12] ~= "" then f[12] else nil,
			})
		end
	end
	return form
end

local cache: { [string]: Form | false } = {}

-- The decoded form of `speciesId`, or nil when the species keeps the procedural five-star look.
function FiveStarForms.get(speciesId: string): Form?
	local known = cache[speciesId]
	if known == false then
		return nil
	elseif known ~= nil then
		return known :: Form
	end
	local text = textOf(speciesId)
	local form = if text then decode(speciesId, text) else nil
	cache[speciesId] = form or false
	return form
end

-- Species with an imported form, sorted.
function FiveStarForms.list(): { string }
	local out = {}
	for _, list in sources do
		for id in list do
			table.insert(out, id)
		end
	end
	table.sort(out)
	return out
end

-- The closest a drawn layer may come to an overlapping face when the drawing leaves no room for
-- Kit.settle's usual gaps: studs at the built size (the PetBuilder spec's z-fight tolerance is 0.02).
local CLOSEST = 0.021

-- Two parts that look the same where they overlap (one paint role and finish, the colour within
-- 0.08 summed over R, G and B, one material and transparency): their front/back order cannot show.
local function alike(spec: PartSpec, rec: Kit.Rec): boolean
	local o, c = rec.part, spec.color
	local material = if spec.neon then Enum.Material.Neon else Enum.Material.SmoothPlastic
	return rec.role == spec.role
		and rec.finish == spec.finish
		and o.Material == material
		and math.abs(o.Transparency - spec.transparency) < 0.01
		and math.abs(o.Color.R - c.R) + math.abs(o.Color.G - c.G) + math.abs(o.Color.B - c.B) < 0.08
end

local function newPart(ctx: Ctx, origin: CFrame, spec: PartSpec, guard: number?)
	local shape: Kit.Shape = if spec.wedge then "wedge" else "block"
	local cframe, size = origin * spec.cframe, spec.size
	if guard then
		cframe, size = Kit.settle(ctx, shape, cframe, size, guard, function(rec: Kit.Rec): boolean
			return alike(spec, rec)
		end)
	end
	local part = Instance.new("Part")
	part.Shape = if spec.wedge then Enum.PartType.Wedge else Enum.PartType.Block
	part.Name = spec.name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.CastShadow = spec.shadow
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Material = if spec.neon then Enum.Material.Neon else Enum.Material.SmoothPlastic
	part.Color = spec.color
	part.Transparency = spec.transparency
	part.Reflectance = spec.reflectance
	part.Size = size
	part.CFrame = cframe
	if spec.rig then
		part:SetAttribute(Kit.RIG, spec.rig)
	end
	if spec.oneSided then
		part:SetAttribute(Kit.ONE_SIDED, spec.oneSided)
	end
	if spec.detached then
		part:SetAttribute(Kit.DETACHED, true)
	end
	part.Parent = ctx.model
	table.insert(ctx.recs, {
		part = part :: BasePart,
		shape = shape,
		role = spec.role,
		finish = spec.finish,
		drawn = { cf = origin * spec.cframe, size = spec.size },
	})
	return part
end

-- Turns the base build in `ctx` (plan, details, before the pivot and scale) into `form`, whose pet
-- space has its origin at `origin` (the base's bottom-centre pivot in the build's space): the base
-- parts the form keeps stay exactly as the base built them, the others go, and the new and reshaped
-- parts are added after them, larger first, each through Kit.settle (the z-fight guard for drawn
-- parts: a face within Kit.FLUSH of an overlapping face of an earlier part moves the least it can to
-- lie clear of it on the side it was drawn on; `scale` is the recipe scale, so the closest gap is
-- CLOSEST studs at the built size). Every part is marked with its scene motion group; the builder
-- wings get the form's hinges. A kept part the base no longer makes (the base changed after the
-- import; the FiveStarForms spec fails) is drawn from the form's copy of it.
function FiveStarForms.apply(ctx: Ctx, form: Form, origin: CFrame, scale: number)
	local kept: { [string]: PartSpec } = {}
	for _, spec in form.parts do
		if spec.inherited then
			kept[spec.name] = spec
		end
	end
	local recs = table.clone(ctx.recs)
	table.clear(ctx.recs)
	local found: { [string]: boolean } = {}
	for _, rec in recs do
		local spec = kept[rec.part.Name]
		if spec then
			found[spec.name] = true
			table.insert(ctx.recs, rec)
		else
			rec.part:Destroy()
		end
	end
	for _, spec in form.parts do
		if spec.inherited and not found[spec.name] then
			newPart(ctx, origin, spec, nil)
		end
	end
	-- larger parts first: a drawn layer settles on the panel under it, so the smaller marking (the
	-- later part) is the one that moves, and forward
	local added: { PartSpec } = {}
	for _, spec in form.parts do
		if not spec.inherited then
			table.insert(added, spec)
		end
	end
	local order: { [PartSpec]: number } = {}
	for k, spec in added do
		order[spec] = k
	end
	table.sort(added, function(a: PartSpec, b: PartSpec): boolean
		local va, vb = a.size.X * a.size.Y * a.size.Z, b.size.X * b.size.Y * b.size.Z
		if math.abs(va - vb) > 1e-9 then
			return va > vb
		end
		return order[a] < order[b]
	end)
	for _, spec in added do
		newPart(ctx, origin, spec, CLOSEST / scale)
	end
	local groupOf: { [string]: string } = {}
	for _, spec in form.parts do
		groupOf[spec.name] = form.groups[spec.group].id
	end
	for _, rec in ctx.recs do
		-- PetRig joins the part only to parts of its scene's motion group
		rec.part:SetAttribute(FiveStarForms.RIG_SET, groupOf[rec.part.Name])
	end
	table.clear(ctx.rigs)
	for _, id in form.wings do
		for _, g in form.groups do
			if g.id == id then
				ctx.rigs[id] = origin * g.pivot
			end
		end
	end
end

return FiveStarForms
