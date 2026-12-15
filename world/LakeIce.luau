--!strict
-- The same polished ice and white highlights on the Polar lakes and the existing Birch and hub ice.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SlickLogic = require(ReplicatedStorage.Shared.Logic.SlickLogic)
local StepRows = require(ReplicatedStorage.Shared.Logic.StepRows)
local Kit = require(script.Parent.Kit)

local LakeIce = {}

LakeIce.COLOR = Color3.fromHex("#A4D8F0")
LakeIce.FROST = Color3.fromHex("#EEF5FC")
LakeIce.GLINT = Color3.fromHex("#F2F7FF")
LakeIce.MATERIAL = Enum.Material.SmoothPlastic

function LakeIce.polish(part: BasePart)
	part.Reflectance = 0.3
	part.CastShadow = false
end

function LakeIce.highlight(part: BasePart)
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
end

function LakeIce.rim(parent: Instance, frame: CFrame, rows: { StepRows.Rect }, top: number)
	for k, spec in SlickLogic.rim(rows, top) do
		local part = Kit.part(parent, `Rim{k}`, spec.size, frame * spec.cframe, LakeIce.FROST, {
			material = LakeIce.MATERIAL,
		})
		LakeIce.highlight(part)
	end
end

function LakeIce.glints(
	parent: Instance,
	frame: CFrame,
	rows: { StepRows.Rect },
	lobes: { SlickLogic.Lobe },
	top: number,
	count: number,
	rng: Random
)
	for k, spec in SlickLogic.glints(lobes, rows, top, count, rng) do
		local part = Kit.part(parent, `Glint{k}`, spec.size, frame * spec.cframe, LakeIce.GLINT, {
			material = LakeIce.MATERIAL,
		})
		LakeIce.highlight(part)
		part.Reflectance = 0.1
	end
end

return LakeIce
