--!strict
-- PetBuilder (GAME_SPEC §4 Pets): turns one species recipe from Config/Pets into the canonical pet
-- Model used in ice, cards (ViewportFrame), exhibit, follower and trade preview. Pure Instance
-- construction from Block and Wedge parts only (owner 2026-12-04: cubes and rectangles, no ovals
-- or balls; bodies and heads are stepped boxes): no meshes, no assets, no services, identical on
-- server, client and in tests.
--
-- The model: anchored, CanCollide/CanQuery/CanTouch off, PrimaryPart "Body" with its pivot at the
-- bottom centre of the pet, facing the pivot's LookVector (-Z). Size: `opts.scale` x the recipe's
-- `p.s`; at scale 1 a plain quad is about 4 studs long.
--
--   local model = PetBuilder.build("birch_fawn", "golden", { cframe = cf, parent = folder })

local Pets = require(script.Parent.Config.Pets)
local Variants = require(script.Parent.Config.Variants)
local Kit = require(script.Parent.PetParts.Kit)
local Plans = require(script.Parent.PetParts.Plans)
local Divine = require(script.Parent.PetParts.PlansDivine)
local Ascendant = require(script.Parent.PetParts.PlansAscendant)
local Celestial = require(script.Parent.PetParts.PlansCelestial)
local Tempest = require(script.Parent.PetParts.PlansTempest)
local Veil = require(script.Parent.PetParts.PlansVeil)
local Elder = require(script.Parent.PetParts.PlansElder)
local Firmament = require(script.Parent.PetParts.PlansFirmament)
local Koi = require(script.Parent.PetParts.PlansKoi)
local legendaryDetails = require(script.Parent.PetParts.LegendaryDetails)
local celestialDetails = require(script.Parent.PetParts.CelestialDetails)
local mythicDetails = require(script.Parent.PetParts.MythicDetails)
local Features = require(script.Parent.PetParts.Features)
local finalInsignia = require(script.Parent.PetParts.FinalInsignia)
local evolve = require(script.Parent.PetParts.Evolution)
local apexWings = require(script.Parent.PetParts.ApexWings)
local ascendedLegend = require(script.Parent.PetParts.AscendedLegend)
local ascendedMyth = require(script.Parent.PetParts.AscendedMyth)
local ascendedCelestial = require(script.Parent.PetParts.AscendedCelestial)
local ascendedApex = require(script.Parent.PetParts.AscendedApex)
local ascendedWild = require(script.Parent.PetParts.AscendedWild)
local FiveStarForms = require(script.Parent.PetParts.FiveStarForms)
local Fx = require(script.Parent.PetParts.Fx)

type Ctx = Kit.Ctx
type Anatomy = Kit.Anatomy

export type Options = {
	stars: number?,
	fitExhibit: boolean?,
	scale: number?, -- multiplies the recipe scale `p.s` (default 1)
	cframe: CFrame?, -- where the bottom-centre pivot goes (default origin, facing -Z)
	parent: Instance?,
	name: string?, -- default: the species id
	tint: Color3?, -- one flat colour for every part (dark silhouette in ice); disables glow and sparkle
	sparkle: boolean?, -- variant sparkle emitter (default true; ViewportFrames do not render particles)
	castShadow: boolean?, -- default true
}

type VariantLook = {
	tint: Color3,
	highlight: Color3?, -- two-tone metal (golden): light parts move toward this, dark parts to `tint`
	k: number, -- how far body colours move to the tint
	reflect: number,
	transparency: number,
	sparkle: Color3,
	rate: number,
}

local PetBuilder = {}

PetBuilder.PLANS = Plans.LIST
PetBuilder.FX = Fx.LIST
PetBuilder.EARS = Features.EARS
PetBuilder.SNOUTS = Features.SNOUTS
PetBuilder.TAILS = Features.TAILS
PetBuilder.VARIANTS = table.clone(Variants.ids) -- normal, frost, golden, crystal, starfall (rev 110)
PetBuilder.MAX_PARTS = 40
-- boolean attribute on parts that float free of the body on purpose (smoke, bubbles, halo)
PetBuilder.DETACHED = Kit.DETACHED
-- string attribute on parts naming their rig group ("WingL", "WingR"); the model carries each
-- group's pivot as the Vector3 attribute RIG_PIVOT .. group (in the model's pivot space, studs at
-- the built scale; a wing flaps about the pivot's forward axis)
PetBuilder.RIG = Kit.RIG
PetBuilder.RIG_PIVOT = "Rig"

-- GAME_SPEC §3 Variants: palette + sparkle (Config/Variants, the one table every view reads)
local LOOKS: { [string]: VariantLook? } = {}
for _, v in Variants.list do
	local tint, sparkle = v.tint, v.sparkle
	if tint and sparkle then
		LOOKS[v.id] = {
			tint = tint,
			highlight = v.highlight,
			k = v.k,
			reflect = v.reflect,
			transparency = v.transparency,
			sparkle = sparkle,
			rate = v.rate,
		}
	end
end

local KNOWN_VARIANT: { [string]: boolean } = {}
for _, v in PetBuilder.VARIANTS do
	KNOWN_VARIANT[v] = true
end

local function newAnatomy(): Anatomy
	return {
		body = CFrame.identity,
		bodySize = Vector3.one,
		head = CFrame.identity,
		headSize = Vector3.one,
		tailBase = CFrame.identity,
		tailScale = 1,
		tailMode = "air",
		tailTip = Vector3.zero,
		neck = CFrame.identity,
		neckR = 0.5,
		hold = Vector3.zero,
		feet = {},
		wingRoot = Vector3.new(0.5, 1, 0),
		wingScale = 1,
		earTips = {},
		eyes = {},
		eyeMode = "front",
		eyeScale = 1,
		eyeSpread = 0.42,
		eyeY = 0.12,
		eyePos = {},
		nose = Vector3.zero,
		snoutTop = -math.huge,
		segs = {},
		wingFrames = {},
		joints = {},
		shell = nil,
		shellSize = nil,
		ground = 0,
		size = 4,
		defaults = {},
	}
end

local function pick(value: any, fallback: string?): string
	if type(value) == "string" then
		return value
	end
	return fallback or "none"
end

-- The colour a part of `color` moves toward: the tint, or for a two-tone metal (golden) the deep
-- tint for dark parts and the bright highlight for light ones, so the species' pattern survives as
-- shades of gold instead of one flat wash (QA 2026-12-04: golden read beige).
local function targetOf(color: Color3, look: VariantLook): Color3
	local hi = look.highlight
	if not hi then
		return look.tint
	end
	local lum = 0.2126 * color.R + 0.7152 * color.G + 0.0722 * color.B
	return look.tint:Lerp(hi, math.clamp((lum - 0.2) / 0.6, 0, 1))
end

-- The colour a body part of `color` takes in `variant` (applyVariant; `role` "fixed": a fixed paint,
-- which moves less). Pure, for tests/Cnt02.spec's colour checks.
function PetBuilder.variantColor(color: Color3, variant: string, role: string?): Color3
	local look = LOOKS[variant]
	if not look then
		return color
	end
	local k = if role == "fixed" then look.k * 0.8 else look.k
	return color:Lerp(targetOf(color, look), k)
end

-- recolour by variant; eyes, shines and eye rims keep their look so faces stay readable
local function applyVariant(ctx: Ctx, look: VariantLook)
	for _, rec in ctx.recs do
		local part = rec.part
		local name = part.Name
		if
			rec.role == "eye"
			or rec.role == "shine"
			or string.sub(name, 1, 6) == "EyeRim"
			or string.sub(name, 1, 7) == "EyeBall"
		then
			continue
		end
		local target = targetOf(part.Color, look)
		if rec.finish == "neon" or rec.finish == "mark" then
			-- glow, and a marking that names the species (Kit "mark": a fish's bands, its mouth), takes
			-- about a third of the tint and stays opaque, so a see-through variant keeps the pattern
			-- (Codex pet review 2026-12-10: the crystal Stripefin lost its three bands and its mouth)
			part.Color = part.Color:Lerp(target, look.k * 0.35)
			continue
		end
		local k = if rec.role == "fixed" then look.k * 0.8 else look.k
		part.Color = part.Color:Lerp(target, k)
		part.Reflectance = math.max(part.Reflectance, look.reflect)
		-- Kit "solid": a part sitting behind the head from the card view stays opaque, so it is drawn
		-- in the opaque pass and the see-through head blends over it; a see-through part there could
		-- be drawn over the head (Codex pet review 2026-12-10: gills, a scarf and a headdress showed
		-- across crystal faces)
		if look.transparency > 0 and part.Transparency < look.transparency and rec.finish ~= "solid" then
			part.Transparency = look.transparency
		end
	end
end

local function addSparkle(
	body: BasePart,
	look: { sparkle: Color3, tint: Color3, rate: number },
	size: number
): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Name = "VariantSparkle"
	e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	-- G2 judge 2026-12-10 (image 18: a Golden follower on snow showed no sparkle): the pale motes were
	-- added light (LightEmission 0.6) on a white ground. Now each mote starts in the sparkle colour and
	-- deepens to the variant's tint, blends normally and ignores the scene light, so it reads on snow.
	e.Color = ColorSequence.new(look.sparkle, look.tint)
	e.LightEmission = Variants.SPARKLE_EMISSION
	e.LightInfluence = 0
	e.ZOffset = 0.5 -- drawn in front of the body it circles
	e.Rate = look.rate
	e.Lifetime = NumberRange.new(0.6, 1.2)
	e.Speed = NumberRange.new(0.3, 0.8)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.3, Variants.SPARKLE_SIZE * size),
		NumberSequenceKeypoint.new(1, 0),
	})
	e.Parent = body
	return e
end

-- The variant sparkle on `body` for a model at `scale` (its PetBuilder scale times the recipe scale);
-- nil for a variant without one (normal). Every view adds it through PetDisplay (CNT-02).
function PetBuilder.sparkle(body: BasePart, variant: string, scale: number): ParticleEmitter?
	local look = LOOKS[variant]
	if not look then
		return nil
	end
	return addSparkle(body, look, scale)
end

-- Stars on a normal pet use its native accent and coat instead of a variant tint.
-- The caller registers this single emitter with the existing distance and Low FX budget.
function PetBuilder.evolutionSparkle(body: BasePart, color: Color3, rate: number, scale: number): ParticleEmitter
	return addSparkle(body, { sparkle = color, tint = body.Color, rate = rate }, scale)
end

-- true extents of the built parts in pet space
local function bounds(ctx: Ctx): (Vector3, Vector3)
	local lo = Vector3.new(math.huge, math.huge, math.huge)
	local hi = -lo
	for _, rec in ctx.recs do
		local c = rec.part.CFrame.Position
		local ext =
			Vector3.new(Kit.extent(rec, Vector3.xAxis), Kit.extent(rec, Vector3.yAxis), Kit.extent(rec, Vector3.zAxis))
		lo = lo:Min(c - ext)
		hi = hi:Max(c + ext)
	end
	return lo, hi
end

local WOLF_HEAD_PARTS: { [string]: boolean } = {
	Head = true,
	HeadCore = true,
	Ear = true,
	EarInner = true,
	Snout = true,
	Nose = true,
	Eye = true,
	EyeShine = true,
	Ruff = true,
}

local function levelWolfHead(ctx: Ctx)
	local head = ctx.model:FindFirstChild("Head") :: BasePart
	local pivot = CFrame.new(head.CFrame.Position)
	local turn = pivot * CFrame.Angles(math.rad(-24), 0, 0) * pivot:Inverse()
	for _, rec in ctx.recs do
		if WOLF_HEAD_PARTS[(string.gsub(rec.part.Name, "%d+$", ""))] then
			rec.part.CFrame = turn * rec.part.CFrame
		end
	end
end

-- Builds the canonical model of `speciesId`. `variant` is "normal" (default), "frost", "golden"
-- or "crystal". Errors on an unknown species, variant, plan, feature or fx id.
function PetBuilder.build(speciesId: string, variant: string?, opts: Options?): Model
	local sp = Pets.byId[speciesId]
	if not sp then
		error(`PetBuilder: unknown species "{tostring(speciesId)}"`, 2)
	end
	return PetBuilder.buildSpecies(sp, variant, opts)
end

-- Builds from a recipe table (same shape as Config/Pets entries); used by tools and tests.
function PetBuilder.buildSpecies(sp: Pets.Species, variant: string?, opts: Options?): Model
	local v = variant or "normal"
	if not KNOWN_VARIANT[v] then
		error(`PetBuilder: unknown variant "{tostring(variant)}"`, 2)
	end
	local o: Options = opts or {}
	local planFn = (Plans :: any)[sp.plan]
	if type(planFn) ~= "function" then
		error(`PetBuilder: unknown body plan "{sp.plan}" for {sp.id}`)
	end

	Kit.newBuild()
	local model = Instance.new("Model")
	model.Name = o.name or sp.id
	local look = LOOKS[v]
	local ctx: Ctx = {
		model = model,
		pal = {
			b = Color3.fromHex(sp.c[1]),
			s = Color3.fromHex(sp.c[2]),
			a = Color3.fromHex(sp.c[3]),
			eye = Kit.C.eye,
			shine = Kit.C.shine,
		},
		recs = {},
		p = sp.p,
		has = {},
		flags = { translucentBody = look ~= nil and look.transparency > 0 },
		plan = sp.plan,
		speciesId = sp.id,
		count = {},
		rigs = {},
	}
	local handlers = {}
	for _, id in sp.fx do
		local h = Fx.HANDLERS[id]
		if not h then
			error(`PetBuilder: unknown fx "{id}" on {sp.id}`)
		end
		ctx.has[id] = true
		table.insert(handlers, h)
	end

	-- A hand-made five-star form (FiveStarForms, from its Blender scene) replaces the procedural
	-- five-star changes: the base is built as for stars 1-4, then turned into the form. Ice keeps the
	-- base silhouette.
	local form = if o.stars == 5 and not o.tint then FiveStarForms.get(sp.id) else nil

	-- A bespoke silhouette supplies its own face and details. Keep the catalog plan
	-- for motion and the common finish below for variants, evolution and scaling.
	local signature = Divine[sp.id]
		or Ascendant[sp.id]
		or Celestial[sp.id]
		or Koi[sp.id]
		or Tempest[sp.id]
		or Veil[sp.id]
		or Elder[sp.id]
		or Firmament[sp.id]
	if signature then
		signature(ctx, newAnatomy())
	else
		-- 1. flags, 2. body plan, 3. shared features, 4. face shaping, 5. eyes and mouth, 6. extras
		for _, h in handlers do
			if h.pre then
				h.pre(ctx)
			end
		end
		local A = newAnatomy()
		planFn(ctx, A)
		Features.ears(ctx, A, pick(sp.p.ears, A.defaults.ears))
		Features.snout(ctx, A, pick(sp.p.snout, A.defaults.snout))
		Features.tail(ctx, A, pick(sp.p.tail, A.defaults.tail))
		for _, h in handlers do
			if h.shape then
				h.shape(ctx, A)
			end
		end
		Features.eyes(ctx, A)
		local mouth = tonumber(ctx.flags.mouth)
		if mouth and not ctx.flags.noMouth then
			Features.mouth(ctx, A, mouth * math.min(A.headSize.X, 1.6), tonumber(ctx.flags.mouthY))
		end
		for _, h in handlers do
			if h.post then
				h.post(ctx, A)
			end
		end
	end

	if sp.rarity == "legendary" then
		legendaryDetails(ctx)
	elseif sp.rarity == "mythic" then
		mythicDetails(ctx)
	elseif sp.rarity == "celestial" then
		celestialDetails(ctx)
	elseif sp.rarity == "transcendent" or sp.rarity == "divine" then
		apexWings(ctx)
	end

	local formRest: Vector3? = nil
	if form then
		local low, high = bounds(ctx)
		formRest = high - low -- the outline the pedestal was sized on, as the procedural path measures it
		if sp.id == "howl_wolf" and sp.p.headUp then
			levelWolfHead(ctx) -- as the base does below: the form was drawn on the levelled head
			low, high = bounds(ctx)
		end
		-- the form's origin: the base's pivot (bottom centre), as below
		FiveStarForms.apply(
			ctx,
			form,
			CFrame.new((low.X + high.X) / 2, low.Y, (low.Z + high.Z) / 2),
			tonumber(sp.p.s) or 1
		)
	end

	-- finish: bottom-centre pivot, scale, placement
	local body = model:FindFirstChild("Body") :: BasePart?
	assert(body, `PetBuilder: plan {sp.plan} made no Body part`)
	local lo, hi = bounds(ctx)
	local fit = 1
	if formRest then
		if o.fitExhibit then
			-- the pedestal was sized on the base form: fit the five-star outline inside it
			local ratios = formRest / (hi - lo)
			fit = math.min(1, ratios.X, ratios.Y, ratios.Z)
		end
	elseif o.stars == 5 and not o.tint then
		local rest = hi - lo
		evolve(ctx)
		if sp.rarity == "legendary" then
			ascendedLegend(ctx)
		elseif sp.rarity == "mythic" then
			ascendedMyth(ctx)
		elseif sp.rarity == "celestial" then
			ascendedCelestial(ctx)
		elseif sp.rarity == "transcendent" or sp.rarity == "divine" then
			ascendedApex(ctx)
		elseif sp.rarity == "common" or sp.rarity == "uncommon" or sp.rarity == "rare" or sp.rarity == "epic" then
			ascendedWild(ctx)
		end
		lo, hi = bounds(ctx)
		if o.fitExhibit then
			-- The pedestal was sized using the original footprint. Fit the new outline
			-- inside it without stretching a limb or changing the inherited size record.
			local ratios = rest / (hi - lo)
			fit = math.min(1, ratios.X, ratios.Y, ratios.Z)
		end
	end
	if sp.id == "howl_wolf" and sp.p.headUp and not form then
		-- Keep the assembled face and ★5 ear shapes. Clearing headUp earlier
		-- also changes face spacing during Kit's coplanar-face correction.
		levelWolfHead(ctx)
		lo, hi = bounds(ctx)
	end
	local pivotLocal = CFrame.new((lo.X + hi.X) / 2, lo.Y, (lo.Z + hi.Z) / 2)
	local k = fit * (o.scale or 1) * (tonumber(sp.p.s) or 1)
	local target = o.cframe or CFrame.identity
	local toPivot = pivotLocal:Inverse()
	-- Preserve full bounds and all anatomical surfaces. In single-colour ice
	-- the two painted eyes and their glints are the same colour as the head.
	-- A cyclops's central eye IS its face, so retain that complete assembly.
	local count = #ctx.recs
	for _, rec in ctx.recs do
		local part = rec.part
		if o.tint and not sp.p.eye then
			local mark = string.gsub(part.Name, "%d+$", "")
			if mark == "Eye" or mark == "EyeShine" or mark == "EyeLid" or mark == "Pupil" then
				part:Destroy()
				count -= 1
				continue
			end
		end
		if o.tint then
			part.Color = o.tint
			part.Material = Enum.Material.SmoothPlastic
			part.Transparency = 0
			part.Reflectance = 0
		end
		local rel = toPivot * part.CFrame
		part.Size *= k
		part.CFrame = target * (CFrame.new(rel.Position * k) * rel.Rotation)
		if o.castShadow == false then
			part.CastShadow = false
		end
	end

	if not o.tint and look then
		applyVariant(ctx, look)
		if o.sparkle ~= false then
			addSparkle(body, look, k)
		end
	end

	if o.stars == 5 and not o.tint then
		finalInsignia(ctx)
	end
	model.PrimaryPart = body
	body.PivotOffset = body.CFrame:Inverse() * target
	model:SetAttribute("Species", sp.id)
	model:SetAttribute("Variant", v)
	model:SetAttribute("Plan", sp.plan)
	model:SetAttribute("PartCount", count)
	model:SetAttribute("Height", (hi.Y - lo.Y) * k)
	model:SetAttribute("Length", (hi.Z - lo.Z) * k)
	model:SetAttribute("Width", (hi.X - lo.X) * k)
	-- rig pivots (ANM-01): each group's pivot in the model's pivot space at the built scale; a part's
	-- group is its `Rig` attribute (Kit.RIG)
	for group, at in ctx.rigs do
		model:SetAttribute(PetBuilder.RIG_PIVOT .. group, toPivot * at * k)
	end
	if o.parent then
		model.Parent = o.parent
	end
	return model
end

-- the recipe scale of a species (1 when the recipe has none), for callers that frame models
function PetBuilder.speciesScale(speciesId: string): number
	local sp = Pets.byId[speciesId]
	return if sp then tonumber(sp.p.s) or 1 else 1
end

return PetBuilder
