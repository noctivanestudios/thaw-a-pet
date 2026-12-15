--!strict
-- Lifetime personal catches. Album stamps and Spark bests also include trades,
-- so neither ownership nor discovery is evidence of a personal catch.
local Pets = require(script.Parent.Parent.Config.Pets)
local Variants = require(script.Parent.Parent.Config.Variants)
local IceClasses = require(script.Parent.Parent.Config.IceClasses)
local Spark = require(script.Parent.SparkLogic)

local Mastery = {}
local thresholds: { [string]: { number } } = {
	common = { 1, 10, 30, 100, 250 },
	uncommon = { 1, 7, 20, 70, 175 },
	rare = { 1, 5, 15, 50, 125 },
	epic = { 1, 3, 10, 30, 75 },
	legendary = { 1, 2, 5, 15, 30 },
	mythic = { 1, 2, 4, 8, 15 },
	celestial = { 1, 2, 3, 5, 10 },
	transcendent = { 1, 2, 3, 4, 7 },
	divine = { 1, 2, 3, 4, 5 },
}

local minSize, maxSize = math.huge, 0
for _, class in IceClasses.list do
	minSize = math.min(minSize, class.size[1])
	maxSize = math.max(maxSize, class.size[2])
end

local function validSize(n: any): boolean
	return type(n) == "number" and n >= minSize and n <= maxSize
end

function Mastery.rank(rarity: string, count: number): (number, number?)
	local levels = thresholds[rarity]
	for i, target in levels do
		if count < target then
			return i - 1, target
		end
	end
	return #levels, nil
end

local function ensure(profile: any, id: string): any
	if not profile.speciesRecords then
		profile.speciesRecords = {}
	end
	local map = profile.speciesRecords
	if not map[id] then
		map[id] = { count = 0, looks = {} }
	end
	return map[id]
end

-- Called only inside the successful grant. One highlight per card, all records updated.
export type Highlight = { kind: string, before: number, after: number }
export type Promotion = { level: number, remaining: number? }
function Mastery.caught(profile: any, pet: any): (Highlight?, Promotion?)
	local r = ensure(profile, pet.sp)
	local highlight: Highlight? = nil
	r.count += 1
	if Variants.byId[pet.va] then
		r.looks[pet.va] = true
	end
	if validSize(pet.sz) then
		if r.max and pet.sz > r.max then
			highlight = { kind = "largest", before = r.max, after = pet.sz }
		elseif r.min and pet.sz < r.min then
			highlight = { kind = "smallest", before = r.min, after = pet.sz }
		end
		r.min = math.min(r.min or pet.sz, pet.sz)
		r.max = math.max(r.max or pet.sz, pet.sz)
	end
	if Spark.isGrade(pet.sk) and (not r.spark or pet.sk > r.spark) then
		if r.spark and not highlight then
			highlight = { kind = "spark", before = r.spark, after = pet.sk }
		end
		r.spark = pet.sk
	end
	-- A new rank and a personal record can come from the same catch.
	local species = Pets.byId[pet.sp]
	local levels = if species then thresholds[species.rarity] else nil
	local level = if levels then table.find(levels, r.count) else nil
	if levels and level then
		local target = levels[level + 1]
		return highlight, { level = level, remaining = if target then target - r.count else nil }
	end
	return highlight, nil
end

function Mastery.evolved(profile: any, id: string)
	ensure(profile, id).evolved = true
end

-- Sparse and additive in v5. Repair independently so a bad grade never loses
-- a valid lifetime count and no malformed value can award a rank.
function Mastery.repair(profile: any): boolean
	local old = profile.speciesRecords
	local clean: { [string]: any } = {}
	profile.speciesRecords = clean
	if type(old) ~= "table" then
		return old ~= nil
	end
	local changed = false
	for id, raw in old do
		if type(id) ~= "string" or not Pets.byId[id] or type(raw) ~= "table" then
			changed = true
			continue
		end
		local n = raw.count
		if type(n) ~= "number" or n < 0 or n > 9007199254740991 or n % 1 ~= 0 then
			n, changed = 0, true
		end
		local r: any = { count = n, looks = {}, evolved = if raw.evolved == true then true else nil }
		if n > 0 then
			if validSize(raw.min) then
				r.min = raw.min
			end
			if validSize(raw.max) then
				r.max = raw.max
			end
			if r.min and r.max and r.min > r.max then
				r.min, r.max = r.max, r.min
			end
			if Spark.isGrade(raw.spark) then
				r.spark = raw.spark
			end
			if type(raw.looks) == "table" then
				for look, value in raw.looks do
					if value == true and Variants.byId[look] then
						r.looks[look] = true
					else
						changed = true
					end
				end
			end
		end
		if
			r.min ~= raw.min
			or r.max ~= raw.max
			or r.spark ~= raw.spark
			or r.evolved ~= raw.evolved
			or type(raw.looks) ~= "table"
		then
			changed = true
		end
		if n > 0 or r.evolved then
			clean[id] = r
		end
	end
	return changed
end

function Mastery.view(profile: any, id: string, comet: boolean, great: boolean): { [string]: any }
	local r = profile.speciesRecords and profile.speciesRecords[id]
	local count = if r then r.count else 0
	local level, target = Mastery.rank(Pets.byId[id].rarity, count)
	local total, caught = 0, 0
	for _, look in Variants.list do
		local has = r and r.looks[look.id]
		if has or ((look.id ~= "starfall" or comet) and (look.id ~= "radiant" or great)) then
			total += 1
			if has then
				caught += 1
			end
		end
	end
	return {
		count = count,
		level = level,
		target = target,
		colors = caught,
		total = total,
		min = r and r.min,
		max = r and r.max,
		spark = r and r.spark,
		evolved = r and r.evolved,
	}
end

return Mastery
