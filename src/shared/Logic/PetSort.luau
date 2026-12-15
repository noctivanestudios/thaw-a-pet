--!strict
-- Pets panel order (owner 2026-12-04: "add sorting by income"). Pure: the header's Sort button
-- cycles MODES; `sort` orders uids in place. "rarity" is the old order (PetLogic.sortIds: rarest
-- first, then name, size, date); "income" puts the highest own income first; "newest" the latest
-- catch first. Ties keep the rarity order, so the list never shuffles between refreshes.

local PetTypes = require(game:GetService("ReplicatedStorage").Shared.Config.PetTypes)
local PetLogic = require(script.Parent.PetLogic)
local PetLook = require(script.Parent.PetLook)

local PetSort = {}

PetSort.MODES = { "rarity", "income", "newest", "type", "size", "stars", "follow", "base", "off" }
PetSort.DEFAULT = "off"

function PetSort.matches(rec: any, variant: string?, petType: string?): boolean
	return (not variant or PetLook.variantOf(rec.va) == variant) and (not petType or PetTypes.has(rec.sp, petType))
end

function PetSort.next(mode: string): string
	local i = table.find(PetSort.MODES, mode) or 0
	return PetSort.MODES[i % #PetSort.MODES + 1]
end

local function finite(n: any): number
	return if type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge then n else 0
end

-- `incomeOf(record)` gives a pet's own income/s (the panel's EconomyLogic.petIncome).
function PetSort.sort(
	pets: { [string]: any },
	ids: { string },
	mode: string,
	incomeOf: (any) -> number,
	placement: PetLogic.Guards?
)
	PetLogic.sortIds(pets, ids)
	if mode == "follow" or mode == "base" then
		if placement then
			PetSort.followersFirst(ids, if mode == "follow" then placement.followers else placement.exhibit)
		end
		return
	end
	if mode == "off" or mode == "rarity" or not table.find(PetSort.MODES, mode) then
		return
	end
	local rank: { [string]: number } = {}
	local key: { [string]: number } = {}
	local group: { [string]: string } = {}
	for i, id in ids do
		rank[id] = i
		local rec = pets[id]
		if mode == "type" then
			local tags = PetTypes.bySpecies[rec.sp]
			group[id] = if tags then tags[1] else "~"
		elseif mode == "size" then
			-- The world extent, without building models while opening a large inventory.
			key[id] = PetLogic.worldExtent(rec.sp, rec.sz)
		elseif mode == "stars" then
			key[id] = finite(rec.stars or 1)
		else
			key[id] = if mode == "income" then finite(incomeOf(rec)) else finite(rec.at)
		end
	end
	table.sort(ids, function(a, b)
		if mode == "type" and group[a] ~= group[b] then
			return group[a] < group[b]
		end
		if key[a] ~= key[b] then
			return key[a] > key[b]
		end
		return rank[a] < rank[b]
	end)
end

-- Stable partition for the two explicit placement modes. Other sorts ignore placement.
function PetSort.followersFirst(ids: { string }, members: { [string]: boolean })
	local first, rest = {}, {}
	for _, id in ids do
		table.insert(if members[id] then first else rest, id)
	end
	table.move(rest, 1, #rest, #first + 1, first)
	table.move(first, 1, #first, 1, ids)
end

return PetSort
