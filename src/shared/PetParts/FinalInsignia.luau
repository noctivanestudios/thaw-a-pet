--!strict
-- Five-star engravings on the original lacquer, armour and jewels. PetBuilder
-- calls this after the variant coat is applied. No geometry or moving effects.
local Kit = require(script.Parent.Kit)
local Pets = require(script.Parent.Parent.Config.Pets)
local Rarities = require(script.Parent.Parent.Config.Rarities)

type Motif = "leaf" | "sun" | "star" | "tide" | "ice"
type Panel = { part: string, face: Enum.NormalId, motif: Motif, span: number, rise: number }
local function front(part: string, motif: Motif, span: number?, rise: number?): Panel
	return { part = part, face = Enum.NormalId.Front, motif = motif, span = span or 0.82, rise = rise or 0 }
end
local function top(part: string, motif: Motif, span: number?): Panel
	return { part = part, face = Enum.NormalId.Top, motif = motif, span = span or 0.82, rise = 0 }
end

-- One clear patch on a flat block per animal. Span is relative to the
-- shorter face dimension. Keep eyes, moving joints and wedge slopes clear.
local panels: { [string]: Panel } = {
	elderbark_bear = top("LeavesCore", "leaf"),
	drillhorn = front("DrillBit1", "sun"), -- the imported five-star drill (PetParts/FiveStarForms)
	amberheart_wyrm = top("AmberCrystal", "sun"),
	tusk_narwhal = top("Speckle6", "ice"),
	highfin_orca = front("Body", "tide", 0.39, 0.23),
	pearl_leviathan = front("Pearl3", "tide"),
	antler_moose = top("BodyCore", "leaf"),
	starback_boar = front("Belly", "star", 0.39, -0.23),
	nightveil_kitsune = top("TailTip3", "star"),
	ember_ram = top("Wool4", "sun"),
	cinder_griffin = front("Belly", "sun", 0.46),
	obsidian_drake = front("Belly", "sun", 0.46),
	anvil_bull = front("Belly", "sun", 0.38),
	solar_phoenix = front("Flame", "sun"),
	hypno_chameleon = top("Casque", "star"),
	gilled_hellbender = top("BodyCore", "tide", 0.57),
	myco_basilisk = front("Head", "leaf", 0.53),
	spore_dragon = front("Belly", "leaf", 0.48),
	axolotl_king = front("CrownGem", "star"),
	grotto_hydra = front("Sunstone", "sun"),
	polar_cub = front("Belly", "ice", 0.43),
	beluga = top("BodyCore", "tide", 0.57),
	musk_ox = top("HornBoss", "ice"),
	aurora_reindeer = top("BodyCore", "ice", 0.51),
	ice_wyvern = top("BodyCore", "ice", 0.61),
	comet_seal = top("HeadCore", "star", 0.62),
	star_mammoth = front("Forelock", "star"),
	starlight_moth = top("ThoraxCore", "star"),
	aurora_leviathan = front("Star", "ice"),
	eclipse_owlbear = front("Sunstone", "sun"),
	cloud_crane = top("RedCrown", "sun"),
	dream_tapir = top("Saddle2", "star", 0.56),
	golden_monkey = front("Sun", "sun"),
	halo_unicorn = front("Belly", "star", 0.58),
	moon_rabbit = front("Mortar", "star"),
	star_koi_dragon = front("Star", "tide"),
	sphinx_cat = front("Sunstone", "sun"),
	seraph_owl = front("Medallion", "star"),
	templeback = front("TempleFinial2", "leaf", 0.6),
	dawnmane_qilin = front("SunSpike3", "sun"),
	lanternwhale = top("Fin", "tide"),
	crowned_slime = front("CrownGem", "star"),
	clockwork_centipede = front("KeyBow2", "sun"),
	wandering_bellshrine = front("FinialTip", "leaf"),
	ironclad_golem = top("HeadCore", "sun", 0.39),
	shieldhorn = top("FrillGemGlow", "leaf"),
	lumenbark_bear = front("Leaf", "leaf", 0.6),
	mist_steed = top("Mane", "tide"),
	moon_maid = front("ApronBib", "star"),
	cloud_courier = top("HairPostCap", "tide"),
	aurora_princess = front("CrownGem", "ice"),
	sir_briar = front("Knot", "leaf"),
	caldera_titan = top("HeadCore", "sun", 0.61),
	ember_cerberus = front("Coal", "sun"),
	abyss_lantern = top("HeadCore", "tide", 0.61),
	thorn_regent = front("CrownGem", "leaf"),
	moonveil_ray = front("Moon", "tide"),
	pale_crown_wyrm = front("Diadem", "ice"),
	aurora_jelly = front("Crest", "tide", 0.39, 0.23),
	thunder_ibex = front("Crest", "ice"),
	sundial_mantis = top("HeadCore", "sun", 0.6),
	auric_scarab = front("Opal", "sun"),
	chime_hare = front("Star", "star"),
	astrolabe_crane = front("Body", "star", 0.58),
	veiled_eye = front("Drop", "star"),
}

-- Simple silhouettes retain their spacing at a distance. All strokes are
-- relative to a square centred on the panel, with at most six flat frames.
local function engrave(gui: SurfaceGui, motif: Motif, center: Vector2, scale: number, ink: Color3, foil: Color3)
	local function stroke(x: number, y: number, w: number, h: number, angle: number, fill: Color3?)
		local f = Instance.new("Frame")
		f.Name = "Inlay"
		f.BorderSizePixel = 0
		f.BackgroundColor3 = fill or ink
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Position = UDim2.fromOffset(math.round(center.X + x * scale), math.round(center.Y + y * scale))
		f.Size = UDim2.fromOffset(math.max(1, math.round(w * scale)), math.max(1, math.round(h * scale)))
		f.Rotation = angle
		f.ZIndex = if fill then 2 else 1
		f.Parent = gui
	end
	if motif == "leaf" then
		stroke(0, 0.12, 0.102, 0.7, 0)
		stroke(0, -0.266, 0.265, 0.265, 45)
		for _, s in { -1, 1 } do
			stroke(s * 0.21, 0.026, 0.333, 0.157, -s * 35)
			stroke(s * 0.155, 0.232, 0.234, 0.09, -s * 35)
		end
	elseif motif == "tide" then
		stroke(0, -0.22, 0.248, 0.248, 45)
		for _, s in { -1, 1 } do
			stroke(s * 0.194, 0.015, 0.484, 0.123, -s * 28)
			stroke(s * 0.127, 0.256, 0.327, 0.084, -s * 28)
		end
	elseif motif == "ice" then
		for _, angle in { 0, 60, 120 } do
			stroke(0, 0, 0.117, 0.92, angle)
		end
		stroke(0, 0, 0.32, 0.32, 45)
		stroke(0, 0, 0.148, 0.148, 45, foil)
	elseif motif == "sun" then
		for _, angle in { 0, 45, 90, 135 } do
			stroke(0, 0, 0.115, 0.935, angle)
		end
		stroke(0, 0, 0.455, 0.455, 45)
		stroke(0, 0, 0.249, 0.249, 45, foil)
	else
		stroke(0, 0, 0.123, 0.94, 0)
		stroke(0, 0, 0.94, 0.123, 0)
		stroke(0, 0, 0.404, 0.404, 45)
		stroke(0, 0, 0.151, 0.151, 45, foil)
	end
end

return function(ctx: Kit.Ctx)
	local panel = panels[ctx.speciesId]
	if not panel then
		return
	end
	local sp = Pets.byId[ctx.speciesId]
	if not sp or Rarities.get(sp.rarity).tier < Rarities.get("legendary").tier then
		return
	end
	local p = ctx.model:FindFirstChild(panel.part)
	if not p or not p:IsA("Part") or p.Shape ~= Enum.PartType.Block then
		return
	end
	local w = p.Size.X
	local h = if panel.face == Enum.NormalId.Top then p.Size.Z else p.Size.Y
	local units = 128 / math.max(w, h)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "FinalInsignia"
	gui.Face = panel.face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(math.round(w * units), math.round(h * units))
	gui.MaxDistance = 72
	gui.LightInfluence = 0.15
	gui.AlwaysOnTop = false
	gui.Active = false
	local dark = p.Color:Lerp(Color3.fromHex("#201733"), 0.83)
	local light = p.Color:Lerp(Color3.fromHex("#FFF4CC"), 0.88)
	local pale = Kit.lum(p.Color) > 0.57
	local center = Vector2.new(0.5, 0.5 - panel.rise) * gui.CanvasSize
	engrave(
		gui,
		panel.motif,
		center,
		math.min(w, h) * units * panel.span,
		if pale then dark else light,
		if pale then light else dark
	)
	gui.Parent = p
end
