-- Offline evidence only. The Node companion captures this JSON without a place build.
local env = require("../../../tools/sim/lune_env")
local serde = require("@lune/serde")
local shared = env.game:GetService("ReplicatedStorage").Shared
local load = env.require
local D = load(shared.Config.EconomyData)
local Pets = load(shared.Config.Pets)
local E = load(shared.Config.Economy)
local Cash = load(shared.Logic.EconomyLogic)
local Catch = load(shared.Logic.CatchLogic)
local Upgrade = load(shared.Logic.UpgradeLogic)
local Bonus = load(shared.Logic.BonusLogic)
local Activity = load(shared.Logic.ActivityLogic)
local Live = load(shared.Logic.LiveOpsLogic)
local Exhibit = load(shared.Logic.ExhibitLogic)
local Huddles = load(env.game:GetService("ServerScriptService").Server.PetMeta.Huddles)
local output = { prices = {}, ring = {}, income = {}, high = {}, gear = {} }
for _, kind in Upgrade.KINDS do
	local costs, track = {}, Upgrade.TRACKS[kind]
	for n = track.min, track.max - 1 do
		local price = assert(Upgrade.price(kind, n))
		assert(price > (costs[#costs] or 0) and price < E.MAX_COINS, kind)
		table.insert(costs, price)
	end
	assert(Upgrade.price(kind, track.max) == nil, kind)
	output.prices[kind] = costs
end
local flags = {
	bonus = Bonus.modifiers({ totals = { catch = Bonus.cap("catch") }, skills = {} }),
	live = Live.modifiers({ catch = { mult = Live.BOOSTS.catch.max } }),
}
local speedup = load(shared.Logic.StatLogic).compute("ringRate", 1, flags)
for i, z in D.zones do
	for speed = 0, D.boots.maxLevel do
		for net = 0, D.net.maxLevel do
			for _, mult in { 1, speedup } do
				table.insert(output.ring, 1 / Catch.fillRate("common", "runner", z.gear, speed, net, i, mult))
			end
		end
	end
end
for _, sp in Pets.list do
	local rates = {}
	for stars = 1, D.evolution.maxStar do
		for grade = 1, #D.spark.factors do
			local rec = { sp = sp.id, stars = stars, sk = grade, va = "normal", sz = 1 }
			local rate = Cash.petIncome(rec, sp)
			rec.sz, rec.va = 2.5, "crystal"
			assert(Cash.petIncome(rec, sp) == rate and Cash.thawCoins(rec, sp) == rate * 15, sp.id)
			table.insert(rates, rate)
		end
	end
	output.income[sp.id] = rates
end

-- Compare legal gear steps in the owner's example at a fixed Speed.
for _, speed in { 20, 31, 32, 48 } do
	for _, net in { 19, 20, 21, 30 } do
		local function seconds(mult)
			return 1 / Catch.fillRate("common", "runner", D.zones[5].gear, speed, net, 5, mult)
		end
		table.insert(
			output.gear,
			{ speed, net, Cash.walkSpeed(speed), Catch.netRadius(net), seconds(1), seconds(speedup) }
		)
	end
end

-- Actual identical copies. Bonus.compute counts only one copy for its talent.
-- Coin and exhibit events run together. No forced or synthetic talent values here.
local function limit(id, stars, grade, count, full)
	local p = { pets = {}, exhibit = {}, followers = {}, huddles = {} }
	for n = 1, count do
		local uid = "p" .. n
		p.exhibit[tostring(n)] = uid
		p.pets[uid] = { sp = id, id = uid, stars = stars, sk = grade, sz = 1, va = "normal" }
	end
	local state = Bonus.compute(p, { active = count, huddles = Huddles.list })
	local perks = { bonus = Bonus.modifiers(state) }
	if full then
		perks.doubleCoins, perks.festival, perks.incomeRush = true, true, true
		perks.exhibitPlus, perks.vip = true, true
		perks.live =
			Live.modifiers({ coins = { mult = Live.BOOSTS.coins.max }, income = { mult = Live.BOOSTS.income.max } })
	end
	assert(count <= Cash.slotCount(#D.slots.prices, perks))
	local steady = Cash.incomeMult(perks, 0)
	local active = if full then Activity.factor(200, 100, { amber = true }, Cash.coinMult(perks, 0), steady) else 1
	local mult = steady * active
	assert(mult <= E.INCOME_MULT_CAP)
	local ips = Cash.petIncome(p.pets.p1, Pets.byId[id]) * count * mult
	local cap = Exhibit.cap(ips, E.COLLECTOR_CAP_SECONDS)
	local stored = 0
	for _ = 1, E.COLLECTOR_CAP_SECONDS do
		stored = Exhibit.accrue(stored, ips, 1, E.COLLECTOR_CAP_SECONDS)
	end
	assert(math.abs(stored - cap) < 1e-10 * cap)
	table.insert(output.high, { id, stars, grade, count, full, mult, ips, cap / ips, cap == E.MAX_COINS })
end
for _, id in { "solar_phoenix", "grotto_hydra", "aurora_leviathan", "lanternwhale" } do
	limit(id, 5, 9, 10, false)
	limit(id, 5, 9, 14, true)
end
for _, n in { 1, 2, 3, 14 } do
	limit("lanternwhale", 1, 4, n, true)
end
print(serde.encode("json", output))
