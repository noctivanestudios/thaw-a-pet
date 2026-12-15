--!strict
-- The Keen nose marker (spec rev 89; SKL-01-AC5/AC7): a small blocky 3D arrow over the marked block,
-- built once on the owner's client (Controllers/SkillFxController) and moved every frame with
-- Workspace:BulkMoveTo. Shape, colours, sizes and motion: Logic/SkillFxLogic ("Keen nose: the marker
-- over the block"). Plain parts only: no GUI of any kind (owner: "don't stuff it into the UI").

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SkillFxLogic = require(ReplicatedStorage.Shared.Logic.SkillFxLogic)

local KeenMarker = {}

-- A Model named "KeenMarker" (unparented) and its parts in SkillFxLogic.KEEN_PIECES order. Pink pieces
-- are Neon (self-lit: the same pink by day and night), plum rim pieces SmoothPlastic. Nothing collides,
-- touches, is hit by raycasts or casts a shadow.
function KeenMarker.build(): (Model, { BasePart })
	local model = Instance.new("Model")
	model.Name = "KeenMarker"
	local parts: { BasePart } = {}
	local sizes = SkillFxLogic.keenLayout(SkillFxLogic.KEEN_H[1])
	for i, piece in SkillFxLogic.KEEN_PIECES do
		local p = Instance.new("Part")
		p.Name = piece.name
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.CastShadow = false
		p.Massless = true
		p.Material = if piece.rim then Enum.Material.SmoothPlastic else Enum.Material.Neon
		p.Color = if piece.rim then SkillFxLogic.KEEN_RIM else SkillFxLogic.KEEN_COLOR
		p.Transparency = 0
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Size = sizes[i]
		p.Parent = model
		parts[i] = p
	end
	return model, parts
end

return KeenMarker
