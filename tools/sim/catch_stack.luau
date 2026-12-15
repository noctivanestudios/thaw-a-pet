--!nocheck
-- Exact uninterrupted contact time across the catalogue. This deliberately
-- excludes approach, misses and time outside the net. No event is started.
local env = require("./lune_env")
local shared = env.game:GetService("ReplicatedStorage").Shared
local Pets = env.require(shared.Config.Pets)
local Bio = env.require(shared.Config.Biomes)
local D = env.require(shared.Config.EconomyData)
local Arch = env.require(shared.Config.Archetypes)
local Catch = env.require(shared.Logic.CatchLogic)
local Bonus = env.require(shared.Logic.BonusLogic)
local Live = env.require(shared.Logic.LiveOpsLogic)
local Stats = env.require(shared.Logic.StatLogic)
local flags = {
	bonus = Bonus.modifiers({ totals = { catch = Bonus.cap("catch") }, skills = {} }),
	live = Live.modifiers({ catch = { mult = Live.BOOSTS.catch.max } }),
}
local stacked = Stats.compute("ringRate", 1, flags)
assert(math.abs(stacked - 2.4) < 1e-8)
local count = 0
print(
	"zone | fastest species | matched | matched stacked | Speed 31 Net 20 | same stacked | max gear stacked | under 1.5s at max"
)
for _, z in Bio.list do
	local fastest, best, tooFast = nil, math.huge, 0
	for _, sp in Pets.list do
		if sp.biome ~= z.id then
			continue
		end
		count += 1
		local function seconds(boots, net, mult)
			local rate =
				Catch.fillRate(sp.rarity, Arch.forSpecies(sp) or "runner", z.rules.gear, boots, net, z.index, mult)
			assert(rate > 0 and rate < math.huge)
			return 1 / rate
		end
		local last, boosted = math.huge, math.huge
		for net = 0, D.net.maxLevel do
			local time = seconds(D.boots.maxLevel, net)
			assert(time < last, sp.id)
			last = time
			local fast = seconds(D.boots.maxLevel, net, stacked)
			assert(fast < boosted and fast < time and fast > 1.5, sp.id)
			boosted = fast
		end
		local at20 = seconds(31, 20)
		local matched = seconds(z.rules.gear * D.boots.perGear, z.rules.gear)
		assert(last <= matched and last <= at20)
		if boosted < 1.5 then
			tooFast += 1
		end
		if last < best then
			best = last
			fastest = string.format(
				"%s | %s | %.3f | %.3f | %.3f | %.3f | %.3f",
				z.id,
				sp.id,
				matched,
				seconds(z.rules.gear * D.boots.perGear, z.rules.gear, stacked),
				at20,
				seconds(31, 20, stacked),
				boosted
			)
		end
	end
	print(fastest .. " | " .. tooFast)
end
assert(count == #Pets.list)
print("Species checked", count)
