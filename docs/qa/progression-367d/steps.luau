-- Run on both checkouts with the same shared Luau paths.
local env = require("../../../tools/sim/lune_env")
local shared = env.game:GetService("ReplicatedStorage").Shared
local D = env.require(shared.Config.EconomyData)
local mode = require("@lune/process").args[1]
-- This local JSON table is instantiated by Lune on every invocation.
-- Load Catch after applying the trial, because its gear table is built once.
if mode == "pair" or mode == "pair-json" then
	D.catch.extraLeadByZone = { grotto = 0.30, polar = 0.30, sanctum = 0.42 }
elseif mode == "candidate" then
	D.catch.extraLeadByZone = { grotto = 0.65, polar = 0.42, sanctum = 0.42 }
else
	assert(mode == nil, "unknown trial")
end
local Catch = env.require(shared.Logic.CatchLogic)
local Pets = env.require(shared.Config.Pets)
local Arch = env.require(shared.Config.Archetypes)
local Bio = env.require(shared.Config.Biomes)
local Bonus = env.require(shared.Logic.BonusLogic)
local Stats = env.require(shared.Logic.StatLogic)
local Live = env.require(shared.Logic.LiveOpsLogic)
local boost = Stats.compute("ringRate", 1, {
	bonus = Bonus.modifiers({ totals = { catch = Bonus.cap("catch") }, skills = {} }),
	live = Live.modifiers({ catch = { mult = Live.BOOSTS.catch.max } }),
})
assert(math.abs(boost - 2.4) < 1e-12)
if mode == "pair-json" then
	local ring = {}
	for i, z in D.zones do
		for speed = 0, D.boots.maxLevel do
			for net = 0, D.net.maxLevel do
				for _, mult in { 1, boost } do
					table.insert(ring, 1 / Catch.fillRate("common", "runner", z.gear, speed, net, i, mult))
				end
			end
		end
	end
	print(require("@lune/serde").encode("json", ring))
	return
end
local function ticks(rate)
	local ring, n = 0, 0
	while ring < 1 do
		ring = Catch.stepRing(ring, true, 0, Catch.TICK, rate, false)
		n += 1
		assert(n < 10000)
	end
	return n
end
local cases, netChecks, speedChecks, speedEqual = 0, 0, 0, 0
local minNet, minFast = math.huge, math.huge
for _, sp in Pets.list do
	local z = Bio.byId[sp.biome]
	local style = Arch.forSpecies(sp) or "runner"
	local above = {}
	for speed = 0, D.boots.maxLevel do
		for net = 0, D.net.maxLevel do
			local last
			for _, mult in { 1, boost } do
				local rate = Catch.fillRate(sp.rarity, style, z.rules.gear, speed, net, z.index, mult)
				assert(rate > 0 and 1 / rate > D.catch.softContactSeconds / 2, sp.id)
				if last then
					assert(rate > last, sp.id)
				end
				last = rate
				-- Before replacement this is the previous Speed at this Net.
				-- Its left neighbor has already advanced to this Speed.
				local k = net * 2 + (if mult > 1 then 2 else 1)
				if net > 0 then
					local slow = above[k - 2]
					assert(rate > slow, sp.id)
					netChecks += 1
					minNet = math.min(minNet, 1 / slow - 1 / rate)
				end
				if speed > 0 then
					assert(rate >= above[k], sp.id)
					speedChecks += 1
					if rate == above[k] then
						speedEqual += 1
					end
				end
				above[k] = rate
				minFast = math.min(minFast, 1 / rate)
				cases += 1
			end
		end
	end
end
print(
	"cells",
	cases,
	"Net strictly better",
	netChecks,
	"Speed never worse",
	speedChecks,
	"Speed equal",
	speedEqual,
	"min Net saving",
	minNet,
	"fastest",
	minFast
)
for _, row in
	{
		{ 5, 31, 19 },
		{ 5, 31, 20 },
		{ 5, 31, 21 },
		{ 5, 24, 15 },
		{ 6, 33, 20 },
		{ 6, 32, 20 },
		{ 7, 41, 26 },
		{ 7, 41, 25 },
		{ 8, 47, 30 },
	}
do
	local zi, speed, net = table.unpack(row)
	local z = D.zones[zi]
	local function rate(mult)
		return Catch.fillRate("common", "runner", z.gear, speed, net, zi, mult)
	end
	print(
		z.id,
		speed,
		net,
		"raw",
		1 / rate(1),
		"ticks",
		ticks(rate(1)),
		"stack",
		1 / rate(boost),
		"ticks",
		ticks(rate(boost))
	)
end
