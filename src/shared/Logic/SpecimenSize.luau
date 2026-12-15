--!strict
-- Individual scale, independent of the species' physical class. Keep exact rolls for records and sorting.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local T = require(ReplicatedStorage.Shared.Config.UiText).collection
local SpecimenSize = {}

function SpecimenSize.label(value: any): string
	local n = if type(value) == "number" and value > 0 and value < math.huge then value else 1
	-- Boundaries match the five ice roll bands, including legacy values outside them.
	if n < 1 then
		return T.specimens.small
	elseif n < 1.25 then
		return T.specimens.regular
	elseif n < 1.6 then
		return T.specimens.large
	elseif n < 2.1 then
		return T.specimens.huge
	end
	return T.specimens.giant
end

function SpecimenSize.range(low: number, high: number): string
	local a, b = SpecimenSize.label(low), SpecimenSize.label(high)
	return if a == b then a else string.format(T.specimenRange, a, b)
end

return SpecimenSize
