--!strict
-- One source of truth with the barrier, including the previous biome's discovery set.
local Biomes = require(script.Parent.Parent.Config.Biomes)
local ZoneLogic = require(script.Parent.ZoneLogic)
local PetLogic = require(script.Parent.PetLogic)
local Goals = {}

-- BlockCracked and the inventory delta may arrive in either order.
function Goals.firstPair(
	record: any,
	inventory: { [string]: any },
	locked: { string }?,
	taught: { [string]: boolean }
): boolean
	if type(record.id) ~= "string" or record.stars ~= 1 then
		return false
	end
	local key = PetLogic.evolveKey(record)
	if taught[key] then
		return false
	end
	local trade: { [string]: boolean } = {}
	if locked then
		for _, id in locked do
			trade[id] = true
		end
	end
	local pets = inventory
	if not pets[record.id] then
		pets = table.clone(pets)
		pets[record.id] = record
	end
	local offer = PetLogic.evolvePicks(pets, record.id, trade)
	if offer.have ~= 2 or offer.have >= offer.need or PetLogic.evolveBlock(pets[record.id], record.id, trade) then
		return false
	end
	taught[key] = true
	return true
end

function Goals.next(state: any): ZoneLogic.Card?
	if not state or not state.zones or not state.zones[Biomes.list[1].id] then
		return nil
	end
	for _, b in Biomes.list do
		if not state.zones[b.id] then
			return ZoneLogic.card(state, b.id)
		end
	end
	return nil
end

function Goals.layout(w: number, h: number, top: number, both: boolean)
	local small = h < 500 or w < 600
	local width = math.min(w - 16, if small then 196 else 258)
	local goal = if small then 68 else 86
	local event = if small then 58 else 72
	local y = math.max(8, top + 8)
	-- On a short screen leave the thumb/jump area alone. The event temporarily
	-- takes the slot and the regular goal returns when it ends.
	local stack = both and y + goal + event + 6 <= h - (if small then 132 else 172)
	return width, goal, event, y, stack
end

return Goals
