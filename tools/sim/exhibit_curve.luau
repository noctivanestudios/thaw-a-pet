--!nocheck
-- lune run tools/sim/exhibit_curve.luau
-- Deterministic companion to the acquisition simulator. Isolate placement, Spark and evolution
-- with real production calculations, then stress collector limits without simulating drop odds.
local env = require("./lune_env")
local shared = env.game:GetService("ReplicatedStorage").Shared
local load = env.require
local Pets = load(shared.Config.Pets)
local Biomes = load(shared.Config.Biomes)
local Economy = load(shared.Config.Economy)
local Talents = load(shared.Config.Talents)
local Pet = load(shared.Logic.PetLogic)
local Spark = load(shared.Logic.SparkLogic)
local Cash = load(shared.Logic.EconomyLogic)
local Place = load(shared.Logic.PlaceLogic)
local Exhibit = load(shared.Logic.ExhibitLogic)
local Bonus = load(shared.Logic.BonusLogic)
local Activity = load(shared.Logic.ActivityLogic)
local Live = load(shared.Logic.LiveOpsLogic)
local Huddles = load(env.game:GetService("ServerScriptService").Server.PetMeta.Huddles)

local function record(sp, id, stars, sk, size)
	return { id = id, sp = sp.id, stars = stars, sk = sk, sz = size or 1, va = "normal" }
end

local function raw(rec)
	return Cash.petIncome(rec, Pets.byId[rec.sp])
end

local function close(a, b)
	assert(math.abs(a - b) <= math.max(1, math.abs(b)) * 1e-10, string.format("%.12g vs %.12g", a, b))
end

local function rates(profile, active)
	local state = Bonus.compute(profile, { active = active, huddles = Huddles.list })
	local sum = 0
	for _, uid in profile.exhibit do
		sum += raw(profile.pets[uid])
	end
	local steady = Bonus.steadyIncome(profile.exhibit, profile.pets, active, 0)
	local perks = { bonus = Bonus.modifiers(state) }
	close(steady, sum * Cash.incomeMult(perks, 0))
	-- Force the coin multiplier to its ceiling as a boundary test, without claiming this
	-- album fraction is attainable. An active catch must have no room beyond the ceiling.
	perks.doubleCoins, perks.festival, perks.incomeRush = true, true, true
	local album = Economy.COIN_MULT_CAP
	local boost = Cash.incomeMult(perks, album) * Activity.room(Cash.coinMult(perks, album))
	assert(boost <= Economy.COIN_MULT_CAP * 2 * (1 + Bonus.cap("income")) + 1e-10)
	close(sum * boost, steady * Economy.COIN_MULT_CAP * 2)
	-- Check a prebuilt pen too. A player can receive the pets in trades, so
	-- this state need not occur during the normal progression simulation.
	perks.live = Live.modifiers({ income = { mult = Live.BOOSTS.income.max } })
	local live = Cash.incomeMult(perks, album)
	local full = live * Activity.room(Cash.coinMult(perks, album), live)
	close(full, Economy.INCOME_MULT_CAP)
	return sum, steady, sum * boost, sum * full
end

local scenarios = {
	{ shown = 1 },
	{ shown = 2 },
	{ shown = 3 },
	{ shown = 3, reserve = 2 },
	{ shown = 2, follow = true },
	{ shown = 2, follow = true, reserve = 2 },
}
local ids = { "a", "b", "c" }
local count, zero, down, mixed, neutral = 0, 0, 0, 0, 0
local function merge(sp, star, best, scenario)
	local p = { pets = {}, exhibit = {}, followers = {}, huddles = {} }
	for i, id in ids do
		local grade = if best == 4
			then (if i == 1 then Spark.COUNT else Spark.DEFAULT)
			elseif best == 0 then Spark.DEFAULT
			elseif best == i then Spark.COUNT
			else 1
		p.pets[id] = record(sp, id, star, grade, 0.8 + i / 10)
		if i <= scenario.shown then
			p.exhibit[tostring(i)] = id
		end
	end
	if scenario.follow then
		p.followers = { "c" }
	end
	for i = 1, scenario.reserve or 0 do
		local id = "reserve" .. i
		p.pets[id] = record(sp, id, star, Spark.DEFAULT)
	end
	local plan = assert(Pet.planEvolve(p, ids))
	assert(plan.result.stars == star + 1 and plan.result.sk == (if best == 0 then Spark.DEFAULT else Spark.COUNT))
	close(plan.result.sz, 1.1)
	local before, steady = rates(p, 3)
	p.pets.new = plan.result
	local place, freed = Place.placeEvolved(p, plan.ids, "new")
	assert(place == (if scenario.follow then "follow" else "show"))
	for _, id in ids do
		p.pets[id] = nil
	end
	if #freed > 0 then
		local skip = Place.followerSet(p)
		p.exhibit = Exhibit.fill(p.exhibit, p.pets, 3, raw, function(uid)
			return skip[uid] == true
		end)
	end
	local after, nextSteady = rates(p, 3)
	if not Cash.earnsPetIncome(sp.id) then
		assert(before == 0 and after == 0 and Cash.thawCoins(plan.result, sp) == 0)
		zero += 1
	else
		assert(before > 0)
		local expected = if scenario.follow then 0 else raw(plan.result)
		close(after, expected + (scenario.reserve or 0) * raw(record(sp, "r", star, Spark.DEFAULT)))
		if scenario.shown == 3 and not scenario.reserve then
			if best == 0 then
				close(after / before, Economy.STAR_INCOME / 3)
				if nextSteady < steady then
					down += 1
				end
			elseif best == 1 and nextSteady < steady then
				mixed += 1
			elseif best == 4 and nextSteady < steady then
				neutral += 1
			end
		end
	end
	count += 1
end

local top = {}
for _, sp in Pets.list do
	for star = 1, Economy.MAX_STAR - 1 do
		for best = 0, 4 do
			for _, scenario in scenarios do
				merge(sp, star, best, scenario)
			end
		end
	end
	local prev = top[sp.biome]
	local function strongest(s)
		local rec = record(s, "p", Economy.MAX_STAR, Spark.COUNT)
		local talent = if Talents.kindOf(s.id) == "income" then Bonus.talentOf(rec) else 0
		return raw(rec) * (1 + math.min(talent, Bonus.cap("income")))
	end
	if not prev or strongest(sp) > strongest(prev) then
		top[sp.biome] = sp
	end
end
print(
	string.format(
		"%d species | %d merges | %d zero-income | losses without reserves: %d C/C/C, %d S+/F/F, %d S+/C/C",
		#Pets.list,
		count,
		zero,
		down,
		mixed,
		neutral
	)
)
print(
	"Zone | best native mono-species | raw 1-star default | raw 5-star best | full steady | forced rate/s | with Live Income/s | seconds to exact limit"
)
for _, zone in Biomes.list do
	local sp = assert(top[zone.id], zone.id)
	local p = { pets = {}, exhibit = {}, followers = {}, huddles = {} }
	for i = 1, Economy.MAX_SLOTS do
		local id = "copy" .. i
		p.pets[id] = record(sp, id, Economy.MAX_STAR, Spark.COUNT)
		p.exhibit[tostring(i)] = id
	end
	local sum, steady, forced, ceiling = rates(p, Economy.MAX_SLOTS)
	local single = p.pets.copy1
	local talent = if Talents.kindOf(sp.id) == "income" then Bonus.talentOf(single) else 0
	close(steady, sum * (1 + math.min(talent, Bonus.cap("income"))))
	local cap = Exhibit.cap(ceiling, Economy.COLLECTOR_CAP_SECONDS)
	assert(ceiling >= forced and cap <= Economy.MAX_COINS)
	local nearCap = math.max(0, cap - ceiling * 0.5)
	assert(Exhibit.accrue(nearCap, ceiling, 1) == cap)
	assert(Exhibit.shownStored(nearCap, ceiling, 1, cap) == cap)
	assert(Exhibit.accrue(cap, steady, 1) == cap)
	assert(Exhibit.collectible(cap, 0) == math.floor(cap))
	assert(Exhibit.collectible(cap, Economy.MAX_COINS - 1) == 1)
	assert(Exhibit.collectible(cap, Economy.MAX_COINS) == 0)
	print(
		string.format(
			"%s | %s | %.5g | %.6g | %.6g | %.6g | %.6g | %.1f",
			zone.id,
			sp.id,
			raw(record(sp, "base", 1, Spark.DEFAULT)),
			raw(single),
			steady,
			forced,
			ceiling,
			Economy.MAX_COINS / ceiling
		)
	)
end
