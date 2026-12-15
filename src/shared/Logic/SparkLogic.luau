--!strict
-- Spark (GAME_SPEC R26, §3 Spark, §5; spec rev 39, owner 2026-12-04): one grade per pet, F .. S+,
-- stored as the whole number 1..9 (`PetRecord.sk`). Pure rules, no Instances or services:
-- * the roll: one integer draw r in 1..TOTAL, the first grade whose cumulative weight reaches r. It
--   takes only a Random, so no weather, boost, pass or product can enter it (policy R1, R3, R4).
--   Systems/Ice rolls it once per prize when the block spawns; re-freeze and expiry keep the prize's
--   roll (R20), so nothing rerolls a grade;
-- * the income factor (EconomyLogic.petIncome); a pet without a grade earns x1 (no Spark);
-- * the save data: the album's best grade per species (`album[sp].b`, never lowered), catches by
--   grade (`stats.byGrade`, keys "1".."9") and the load repair (missing or invalid `sk` -> C+).
-- Numbers: EconomyData.json `spark`.

local EconomyData = require(script.Parent.Parent.Config.EconomyData) :: any

local SparkLogic = {}

local DATA = EconomyData.spark

SparkLogic.LETTERS = table.clone(DATA.letters) :: { string }
SparkLogic.WEIGHTS = table.clone(DATA.weights) :: { number }
SparkLogic.FACTORS = table.clone(DATA.factors) :: { number }
SparkLogic.COUNT = #SparkLogic.WEIGHTS
-- C, the median grade (x1.00, spec rev 170): a missing or invalid grade on load (§5) and a grant without a roll
SparkLogic.DEFAULT = DATA.default :: number

-- Cumulative weights: grade g covers the draws (CUMULATIVE[g - 1], CUMULATIVE[g]].
SparkLogic.CUMULATIVE = {} :: { number }
SparkLogic.TOTAL = 0
do
	local acc = 0
	for i, w in SparkLogic.WEIGHTS do
		assert(type(w) == "number" and w >= 1 and w == math.floor(w), `spark weight {i} must be a whole number >= 1`)
		acc += w
		SparkLogic.CUMULATIVE[i] = acc
	end
	SparkLogic.TOTAL = acc
	assert(#SparkLogic.LETTERS == SparkLogic.COUNT, "spark: one letter per grade")
	assert(#SparkLogic.FACTORS == SparkLogic.COUNT, "spark: one factor per grade")
	for i = 2, SparkLogic.COUNT do
		assert(SparkLogic.FACTORS[i] > SparkLogic.FACTORS[i - 1], "spark: every grade earns more than the one below")
	end
	assert(
		SparkLogic.DEFAULT >= 1
			and SparkLogic.DEFAULT <= SparkLogic.COUNT
			and SparkLogic.DEFAULT == math.floor(SparkLogic.DEFAULT),
		"spark: the default must be a grade"
	)
end

-- A stored grade: a whole number 1..COUNT (NaN, inf, fractions, strings and booleans are not).
function SparkLogic.isGrade(sk: any): boolean
	return type(sk) == "number" and sk == sk and sk == math.floor(sk) and sk >= 1 and sk <= SparkLogic.COUNT
end

-- The grade to keep for a stored value: itself when it is a grade, else C+ (§5).
function SparkLogic.sanitize(sk: any): number
	return if SparkLogic.isGrade(sk) then sk else SparkLogic.DEFAULT
end

-- The grade of one draw r (a whole number 1..TOTAL): the first grade whose cumulative weight reaches r.
function SparkLogic.fromDraw(r: number): number
	for g, cum in SparkLogic.CUMULATIVE do
		if r <= cum then
			return g
		end
	end
	return SparkLogic.COUNT
end

-- One free roll (R26): a single integer draw from `rng` and nothing else.
function SparkLogic.roll(rng: Random): number
	return SparkLogic.fromDraw(rng:NextInteger(1, SparkLogic.TOTAL))
end

-- "F" .. "S+" (an invalid value reads as the grade it is repaired to, C+).
function SparkLogic.letter(sk: any): string
	return SparkLogic.LETTERS[SparkLogic.sanitize(sk)]
end

-- Income factor of a grade (§3 Spark); x1 for a pet without one (the income without Spark).
function SparkLogic.factor(sk: any): number
	return if SparkLogic.isGrade(sk) then SparkLogic.FACTORS[sk] else 1
end

-- The best of several stored grades (each sanitised: an invalid one counts as C+, as after a load).
-- Evolution keeps it (R9). A list cannot hold nil: callers pass sanitize(sk) for a possibly missing
-- grade (PetLogic.planEvolve does).
function SparkLogic.best(grades: { any }): number
	local best = 0
	for _, sk in grades do
		best = math.max(best, SparkLogic.sanitize(sk))
	end
	return if best > 0 then best else SparkLogic.DEFAULT
end

-- Raises an album entry's best grade `b` to `sk`; never lowers it (release, trade and repairs keep
-- it). Returns whether it rose and the best before (nil when the entry had none).
function SparkLogic.noteBest(entry: any, sk: any): (boolean, number?)
	if type(entry) ~= "table" or not SparkLogic.isGrade(sk) then
		return false, nil
	end
	local before = if SparkLogic.isGrade(entry.b) then entry.b else nil
	if before == nil or sk > before then
		entry.b = sk
		return true, before
	end
	return false, before
end

local function isCount(n: any): boolean
	return type(n) == "number" and n == n and n >= 0 and n == math.floor(n) and n < 2 ^ 53
end

-- Counts one catch of grade `sk` in `stats.byGrade` (keys "1".."9", §5).
function SparkLogic.countCatch(stats: any, sk: any)
	if type(stats) ~= "table" or not SparkLogic.isGrade(sk) then
		return
	end
	if type(stats.byGrade) ~= "table" then
		stats.byGrade = {}
	end
	local key = tostring(sk)
	local n = stats.byGrade[key]
	stats.byGrade[key] = (if isCount(n) then n else 0) + 1
end

-- Load repair (§5, rev 39: additive, no version bump), after Migrate.run filled the template:
-- * every pet's `sk` that is not a grade becomes C+ (a missing one silently, as the migration of
--   pre-Spark pets; a present but invalid one is reported as repaired);
-- * an album entry without a valid best `b` takes the best grade owned of its species (none owned:
--   no best); a valid `b` is kept as it is (it is never lowered);
-- * `stats.byGrade` keeps only keys "1".."9" with whole counts >= 0.
-- Never throws on malformed data. Returns the repaired field names (as Migrate.sanitize does).
function SparkLogic.repairProfile(data: any): { string }
	local repaired: { string } = {}
	if type(data) ~= "table" then
		return repaired
	end
	local owned: { [string]: number } = {}
	if type(data.pets) == "table" then
		for id, rec in data.pets do
			if type(rec) ~= "table" then
				continue
			end
			if not SparkLogic.isGrade(rec.sk) then
				if rec.sk ~= nil then
					table.insert(repaired, `pets[{tostring(id)}].sk`)
				end
				rec.sk = SparkLogic.DEFAULT
			end
			if type(rec.sp) == "string" then
				owned[rec.sp] = math.max(owned[rec.sp] or 0, rec.sk)
			end
		end
	end
	if type(data.album) == "table" then
		for sp, entry in data.album do
			if type(entry) ~= "table" or SparkLogic.isGrade(entry.b) then
				continue
			end
			if entry.b ~= nil then
				table.insert(repaired, `album[{tostring(sp)}].b`)
			end
			entry.b = if type(sp) == "string" then owned[sp] else nil
		end
	end
	if type(data.stats) == "table" then
		local byGrade = data.stats.byGrade
		if type(byGrade) ~= "table" then
			if byGrade ~= nil then
				table.insert(repaired, "stats.byGrade")
			end
			data.stats.byGrade = {}
		else
			for key, n in byGrade do
				local g = if type(key) == "string" then tonumber(key) else nil
				if not (g and SparkLogic.isGrade(g) and tostring(g) == key and isCount(n)) then
					byGrade[key] = nil
					table.insert(repaired, `stats.byGrade[{tostring(key)}]`)
				end
			end
		end
	end
	return repaired
end

return SparkLogic
