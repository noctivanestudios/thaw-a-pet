--!strict
-- A strike belongs to one field. The Heartwood shares Sanctum's economy but has
-- its own footprint and clock. No field covers the hub or a border crossing.
local Shared = script.Parent.Parent
local Biomes = require(Shared.Config.Biomes)
local C = require(Shared.Config.WeatherData).THUNDER
local Heartwood = require(Shared.HeartwoodLayout)
local ZoneLogic = require(script.Parent.ZoneLogic)

export type Field = { id: string, origin: Vector3, size: Vector2 }

local Thunder = {}
Thunder.fields = {} :: { Field }
for _, b in Biomes.list do
	table.insert(Thunder.fields, { id = b.id, origin = b.origin, size = b.size })
end
table.insert(Thunder.fields, { id = Heartwood.PART, origin = Heartwood.CENTRE, size = Heartwood.SIZE })

function Thunder.fieldAt(pos: Vector3): string?
	if ZoneLogic.inLobby(pos) then
		return nil
	end
	return ZoneLogic.partAt(pos) or ZoneLogic.areaAt(pos)
end

-- An occupied field occasionally aims at a random resident's previous position.
-- Roll the bias once per strike, independently of the number of residents.
function Thunder.choose(field: Field, residents: { Vector3 }, roll: number, u: number, v: number): Vector3
	if #residents > 0 and roll < C.targetChance then
		return residents[math.min(#residents, 1 + math.floor(u * #residents))]
	end
	local pad = C.radius + 3
	return field.origin + Vector3.new((u - 0.5) * (field.size.X - 2 * pad), 0, (v - 0.5) * (field.size.Y - 2 * pad))
end

function Thunder.hits(field: string, target: Vector3, pos: Vector3): boolean
	local delta = pos - target
	return delta.X ^ 2 + delta.Z ^ 2 <= C.radius ^ 2 and math.abs(delta.Y) <= 10 and Thunder.fieldAt(pos) == field
end

return Thunder
