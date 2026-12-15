--!strict
-- Pet models for the Collection cards and followers (PET-01): the canonical PetBuilder model of the
-- species and variant (owner review 2026-12-04: the placeholder body-plan silhouettes made every pet
-- the same shape with no eyes).
--
-- Contract of `raw`: a Model at scale 1 (the recipe size; about 4 studs long for a plain quad), pivot
-- at the bottom centre, facing the pivot's LookVector (-Z), unparented.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PetsConfig = require(ReplicatedStorage.Shared.Config.Pets)
local PetBuilder = require(ReplicatedStorage.Shared.PetBuilder)
local PetDisplay = require(ReplicatedStorage.Shared.PetDisplay)
local BestiaryLayout = require(ReplicatedStorage.Shared.Logic.BestiaryLayout)

local PetModel = {}

function PetModel.raw(speciesId: string, variant: string): Model?
	if not PetsConfig.byId[speciesId] then
		return nil
	end
	local v = if table.find(PetBuilder.VARIANTS, variant) then variant else "normal"
	return PetBuilder.build(speciesId, v)
end

-- A display model: scaled, anchored and inert (no collisions, queries, touches or physics owner).
function PetModel.build(speciesId: string, variant: string, scale: number): Model?
	local m = PetModel.raw(speciesId, variant)
	if not m then
		return nil
	end
	if scale ~= 1 then
		m:ScaleTo(scale)
	end
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
		end
	end
	return m
end

-- Places `cam` on the line `dir` from `focus` so that every corner of the model's box fits the view
-- (aspect = width / height), with a small margin: a tight fit, so faces stay readable in small cards.
-- The rule lives in Shared/PetDisplay (CNT-02), which every pet view uses.
function PetModel.frame(cam: Camera, m: Model, dir: Vector3, aspect: number, focus: Vector3?)
	PetDisplay.frame(cam, m, dir, aspect, focus)
end

-- A ViewportFrame showing the pet from the front three-quarter view, framed to its size.
function PetModel.viewport(speciesId: string, variant: string, aspect: number?): ViewportFrame?
	local m = PetModel.build(speciesId, variant, 1)
	if not m then
		return nil
	end
	local vp = Instance.new("ViewportFrame")
	vp.Name = "Pet"
	vp.BackgroundTransparency = 1
	vp.LightColor = Color3.new(1, 1, 1)
	vp.LightDirection = Vector3.new(-0.4, -1, -0.6)
	vp.Ambient = Color3.fromRGB(170, 180, 200)
	local cam = Instance.new("Camera")
	cam.FieldOfView = 40
	-- in front (-Z) and a little to the right, above
	PetModel.frame(cam, m, Vector3.new(0.65, 0.45, -1), aspect or 1)
	cam.Parent = vp
	vp.CurrentCamera = cam
	m.Parent = vp
	return vp
end
-- An unfound species' flat dark silhouette (rev 81) as a small icon: the tinted normal look lit by
-- ambient only (BestiaryLayout.SILHOUETTE), from the side and a little in front, where a shape reads
-- best. The Bestiary rows draw it from the number.
function PetModel.silhouette(speciesId: string): ViewportFrame?
	local look = BestiaryLayout.silhouetteLook(speciesId)
	if not look then
		return nil
	end
	local SIL = BestiaryLayout.SILHOUETTE
	local m = PetDisplay.model(look)
	local vp = Instance.new("ViewportFrame")
	vp.Name = "Silhouette"
	vp.BackgroundTransparency = 1
	vp.LightColor = SIL.light
	vp.Ambient = SIL.ambient
	vp.ImageColor3 = Color3.new(1, 1, 1)
	local cam = Instance.new("Camera")
	cam.FieldOfView = 40
	PetModel.frame(cam, m, Vector3.new(1, 0.25, -0.45), 1)
	cam.Parent = vp
	vp.CurrentCamera = cam
	m.Parent = vp
	return vp
end

return PetModel
