--!strict
-- Engine pivot semantics for built pet models in specs (ANM-01 fix, 2026-12-04). Used by
-- tests/PetAnim.spec. Offline (Lune) a PetBuilder model is plain DOM data: no GetPivot or PivotTo,
-- part CFrames are stored as given, and Lune's CFrame:Inverse() is a true matrix inverse. The engine
-- differs in ways that matter to a pose written every frame (Creator Docs, CFrame:Inverse and
-- CFrame:Orthonormalize):
--   * CFrame:Inverse() (and ToObjectSpace) transposes the rotation, which undoes it only when it is
--     orthonormal;
--   * BasePart.CFrame orthonormalizes what it is given; other CFrame properties (PivotOffset) keep it
--     as given.
-- These helpers do what the engine does, so a pivot feedback loop shows offline as it did in Studio
-- (2026-12-04: every animated pet collapsed onto its pivot's vertical axis while the Lune specs
-- passed). In the engine (Studio, Open Cloud) the same calls give the same results.

local EnginePivot = {}

-- Whether `model` is an engine Model (Lune's DOM has no GetPivot).
function EnginePivot.native(model: Model): boolean
	-- world_env models are tables. They implement a cached world pivot for
	-- scenery, which does not follow changes to a PrimaryPart's PivotOffset.
	if type(model) == "table" then
		return false
	end
	local ok, fn = pcall(function()
		return (model :: any).GetPivot
	end)
	return ok and type(fn) == "function"
end

-- CFrame:Inverse() as the engine computes it: the rotation transposed, the translation turned back.
function EnginePivot.inverse(cf: CFrame): CFrame
	local x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = cf:GetComponents()
	local t = CFrame.new(0, 0, 0, r00, r10, r20, r01, r11, r21, r02, r12, r22)
	return t * CFrame.new(-x, -y, -z)
end

-- Sets a part's CFrame as BasePart.CFrame and Workspace:BulkMoveTo do: orthonormalized.
function EnginePivot.setCFrame(part: BasePart, cf: CFrame)
	part.CFrame = cf:Orthonormalize()
end

-- Writes part CFrames (PetAnimController's BulkMoveTo).
function EnginePivot.move(parts: { BasePart }, cframes: { CFrame })
	for i, part in parts do
		EnginePivot.setCFrame(part, cframes[i])
	end
end

-- Model:GetPivot() of a model with a PrimaryPart: PrimaryPart.CFrame * PrimaryPart.PivotOffset.
function EnginePivot.getPivot(model: Model): CFrame
	if EnginePivot.native(model) then
		return model:GetPivot()
	end
	local body = model.PrimaryPart :: BasePart
	return body.CFrame * body.PivotOffset
end

-- Model:PivotTo(target): every part moved by target * GetPivot():Inverse().
function EnginePivot.pivotTo(model: Model, target: CFrame)
	if EnginePivot.native(model) then
		model:PivotTo(target)
		return
	end
	local delta = target * EnginePivot.inverse(EnginePivot.getPivot(model))
	for _, child in model:GetChildren() do
		if child:IsA("BasePart") then
			EnginePivot.setCFrame(child, delta * child.CFrame)
		end
	end
end

-- A part's CFrame in the model's GetPivot() space (GetPivot():ToObjectSpace(part.CFrame)).
function EnginePivot.local_(model: Model, part: BasePart): CFrame
	return EnginePivot.inverse(EnginePivot.getPivot(model)) * part.CFrame
end

return EnginePivot
