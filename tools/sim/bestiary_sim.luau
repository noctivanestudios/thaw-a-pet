--!nocheck
-- (Lune script, not Roblox code: luau-lsp with Roblox definitions cannot resolve @lune modules.)
-- Bestiary sim (spec rev 148, docs/notes/BESTIARY-148.md): what a catalogue does to the chance of each
-- species and to the time it takes to fill a zone's page. Reads the game's own Config/Pets, Biomes,
-- IceClasses, IceLogic (classWeights, fitTier rule, holds) and IceSpawnLogic (fresh class shares), so the
-- odds are the Bestiary's (AlbumLogic.zoneOdds) when every condition holds.
--
--   lune run tools/sim/bestiary_sim.luau                       the catalogue in Config/Pets (and its data checks)
--   lune run tools/sim/bestiary_sim.luau --add docs/notes/BESTIARY-148.json
--                                                             plus the species listed there (and its
--                                                             `glimmeye` entry when Config/Pets lacks it)
--   lune run tools/sim/bestiary_sim.luau --add FILE --compare  before and after side by side
--
-- Model (assumptions, not player data):
-- * A block's species is drawn as IceLogic.rollClass does: class by the zone's fresh spawn shares, tier
--   by the class weights, the tier moved to its fitTier, species equally likely among those the class
--   may hold. R25 conditions as Logic/SpeciesConditions applies them: a species whose condition fails
--   gives its draw to an eligible species of the same tier the class may hold, else the nearest tier.
-- * Contexts: night is (CYCLE - DAY) / CYCLE of the time (DayNightData); Aurora Night is the share of
--   night weather slots WeatherData gives `aurora`. Rev 148's `area = "inner"` species spawn only in
--   blocks of the Radiant Scar's inner part (rev 147): the Scar is reported for its outer and inner
--   blocks separately.
-- * Times: blocks found are a Poisson stream (Poissonized coupon collector: exact mean and median of
--   the blocks to see every species, and to reach k found). Hours = blocks / the zone's catch rate,
--   the free profile's median catches per hour in that zone from `economy_sim` (rev 144 build, ECO
--   report "Trips, walking and blocks per zone"); a player who farms one zone, no rests (spec rev
--   151: no Embers exist). Rare rests (R35) only bind on busy servers and are left out, so the long
--   tails are upper bounds.

local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local env = require("./lune_env")

local Shared = env.game:GetService("ReplicatedStorage").Shared
local Pets = env.require(Shared.Config.Pets)
local Biomes = env.require(Shared.Config.Biomes)
local Economy = env.require(Shared.Config.Economy)
local Rarities = env.require(Shared.Config.Rarities)
local IceClasses = env.require(Shared.Config.IceClasses)
local IceSpawnLogic = env.require(Shared.Logic.IceSpawnLogic)
local DayNightData = env.require(Shared.Config.DayNightData)
local WeatherData = env.require(Shared.Config.WeatherData)

local args = process.args
local function opt(name: string): string?
	for i, a in args do
		if a == "--" .. name then
			return args[i + 1] or ""
		end
	end
	return nil
end
local addFile = opt("add")
local compare = opt("compare") ~= nil

-- free profile, median catches per hour of play in the zone (economy_sim, rev 144 build, 200 runs)
local CATCHES_PER_HOUR = {
	birch = 9 / (5.1 / 60),
	amber = 14 / (11.0 / 60),
	coral = 28 / (17.8 / 60),
	pine = 72 / (34.5 / 60),
	forge = 247 / (65.3 / 60),
	grotto = 567 / (118.7 / 60),
	polar = 1219 / 4.09,
	sanctum = 3201 / 11.55,
}

-- free profile, median hours spent in the zone before the next unlock (economy_sim, same report; the
-- Scar: its unlock to the 20 h horizon)
local HOURS_IN_ZONE = {
	birch = 5.1 / 60,
	amber = 11.0 / 60,
	coral = 17.8 / 60,
	pine = 34.5 / 60,
	forge = 65.3 / 60,
	grotto = 118.7 / 60,
	polar = 4.09,
	sanctum = 11.55,
}
-- the zone milestones (Economy.ALBUM_BIOME_BONUS): found -> income bonus while claimed
local MILESTONES = {}
for _, at in { 5, 10, 15 } do
	table.insert(MILESTONES, { at = at, bonus = assert(Economy.ALBUM_BIOME_BONUS[at]) })
end

local NIGHT = (DayNightData.CYCLE - DayNightData.DAY) / DayNightData.CYCLE
local AURORA = 0
do
	local total, aurora = 0, 0
	for _, w in WeatherData.list do
		total += w.weight
		if w.id == "aurora" then
			aurora = w.weight
		end
	end
	AURORA = aurora / total -- share of night slots (aurora is night-only; every weather may fall at night)
end
local CONTEXTS = {
	{ name = "day", share = 1 - NIGHT, night = false, weather = "" },
	{ name = "night", share = NIGHT * (1 - AURORA), night = true, weather = "" },
	{ name = "aurora", share = NIGHT * AURORA, night = true, weather = "aurora" },
}

-- Catalogue overlay (--add): a copy of each zone's species with the new ones appended ---------------------

local function baseCatalogue()
	local cat = {}
	for _, sp in Pets.list do
		table.insert(cat, {
			id = sp.id,
			name = sp.name,
			biome = sp.biome,
			rarity = sp.rarity,
			size = sp.sizeClass,
			cond = sp.conditions,
			number = sp.number,
		})
	end
	return cat
end

local function withAdded(cat, file: string)
	local data = serde.decode("json", fs.readFile(file))
	local out = table.clone(cat)
	local have = {}
	for _, sp in cat do
		have[sp.id] = true
	end
	local function add(x)
		assert(not have[x.id], `--add: {x.id} is already in the catalogue`)
		assert(Pets.sizeClassById[x.size], `--add: {x.id} has unknown size {x.size}`)
		assert(Rarities.byId[x.rarity], `--add: {x.id} has unknown rarity {x.rarity}`)
		assert(Biomes.byId[x.zone], `--add: {x.id} has unknown zone {x.zone}`)
		have[x.id] = true
		table.insert(out, {
			id = x.id,
			name = x.name or x.id,
			biome = x.zone,
			rarity = x.rarity,
			size = x.size,
			cond = x.cond,
			number = x.n,
		})
	end
	if data.glimmeye and not have[data.glimmeye.id] then
		add(data.glimmeye)
	end
	for _, x in data.species do
		add(x)
	end
	return out
end

-- Odds per context ----------------------------------------------------------------------------------------

local function holdsClass(classId: string, size: string): boolean
	local need = IceClasses.get(Pets.sizeClassById[size].minBlock)
	return IceClasses.get(classId).order >= need.order
end

local function passes(sp, ctx, area: string): boolean
	local c = sp.cond
	if not c then
		return true
	end
	if c.time == "night" and not ctx.night then
		return false
	elseif c.time == "day" and ctx.night then
		return false
	end
	if c.weather and #c.weather > 0 and not table.find(c.weather, ctx.weather) then
		return false
	end
	if c.area and c.area ~= area then
		return false
	end
	return true
end

-- the chance of each species in a new block of `biomeId` in context `ctx` and part `area`
local function zoneOdds(cat, biomeId: string, ctx, area: string)
	local biome = Biomes.get(biomeId)
	local byTier = {}
	for _, sp in cat do
		if sp.biome == biomeId then
			byTier[sp.rarity] = byTier[sp.rarity] or {}
			table.insert(byTier[sp.rarity], sp)
		end
	end
	local counts = IceSpawnLogic.classCounts(biomeId, "fresh")
	local out = {}
	for _, cls in IceClasses.list do
		local share = (counts[cls.id] or 0) / IceSpawnLogic.PER_ZONE
		if share > 0 then
			local function allowed(rarity: string, withCtx: boolean)
				local list = {}
				for _, sp in byTier[rarity] or {} do
					if holdsClass(cls.id, sp.size) and (not withCtx or passes(sp, ctx, area)) then
						table.insert(list, sp)
					end
				end
				return list
			end
			local function fit(rarity: string, withCtx: boolean): string?
				if #allowed(rarity, withCtx) > 0 then
					return rarity
				end
				local at = Rarities.byId[rarity].tier
				local best, bestDist = nil, math.huge
				for i, r in Rarities.list do
					local d = math.abs(i - at)
					if d < bestDist and (biome.mix[i] or 0) > 0 and #allowed(r.id, withCtx) > 0 then
						best, bestDist = r.id, d
					end
				end
				return best
			end
			local weights, total = {}, 0
			for i, r in Rarities.list do
				local w = cls.weights[i] or 0
				if w > 0 and (biome.mix[i] or 0) > 0 and byTier[r.id] and #byTier[r.id] > 0 then
					weights[r.id] = w
					total += w
				end
			end
			for rarity, w in weights do
				-- the roll (IceLogic) without conditions, then SpeciesConditions.apply's replacement
				local tier = fit(rarity, false)
				local list = allowed(tier, false)
				for _, sp in list do
					local p = share * (w / total) / #list
					if passes(sp, ctx, area) then
						out[sp.id] = (out[sp.id] or 0) + p
					else
						local t2 = fit(tier, true)
						if t2 then
							local repl = allowed(t2, true)
							for _, sp2 in repl do
								out[sp2.id] = (out[sp2.id] or 0) + p / #repl
							end
						end
					end
				end
			end
		end
	end
	return out
end

-- time-averaged rate per block of each species of the zone (part `area`)
local function rates(cat, biomeId: string, area: string)
	local q = {}
	for _, ctx in CONTEXTS do
		for id, p in zoneOdds(cat, biomeId, ctx, area) do
			q[id] = (q[id] or 0) + ctx.share * p
		end
	end
	return q
end

-- Poissonized coupon collector -----------------------------------------------------------------------------

-- P(at least k of the species with rates qs are found by t blocks): Poisson-binomial tail
local function atLeast(qs, k: number, t: number): number
	local dp = { [0] = 1 }
	local n = 0
	for _, q in qs do
		local p = 1 - math.exp(-q * t)
		n += 1
		dp[n] = 0
		for j = n, 1, -1 do
			dp[j] = dp[j] * (1 - p) + dp[j - 1] * p
		end
		dp[0] = dp[0] * (1 - p)
	end
	local s = 0
	for j = k, n do
		s += dp[j]
	end
	return s
end

local function median(qs, k: number): number
	local lo, hi = 0, 1
	while atLeast(qs, k, hi) < 0.5 do
		hi *= 2
		if hi > 1e12 then
			return math.huge
		end
	end
	for _ = 1, 80 do
		local mid = (lo + hi) / 2
		if atLeast(qs, k, mid) < 0.5 then
			lo = mid
		else
			hi = mid
		end
	end
	return hi
end

local function mean(qs, k: number): number
	-- E[T] = integral of P(fewer than k by t) dt, on a log grid
	local sum = 0
	local u0, u1, steps = math.log(0.01), math.log(1e10), 6000
	local du = (u1 - u0) / steps
	for i = 0, steps - 1 do
		local t = math.exp(u0 + (i + 0.5) * du)
		sum += (1 - atLeast(qs, k, t)) * t * du
	end
	return sum
end

-- Report ----------------------------------------------------------------------------------------------------

local TIER_SHORT = { "C", "U", "R", "E", "L", "M", "Ce", "T", "D" }

local function fmtBlocks(b: number): string
	if b == math.huge then
		return "never"
	elseif b >= 1e6 then
		return string.format("%.1fM", b / 1e6)
	elseif b >= 1e4 then
		return string.format("%.0fK", b / 1e3)
	elseif b >= 1e3 then
		return string.format("%.1fK", b / 1e3)
	end
	return string.format("%.0f", b)
end

local function fmtHours(h: number): string
	if h == math.huge then
		return "never"
	elseif h < 1 then
		return string.format("%.0f min", h * 60)
	elseif h < 100 then
		return string.format("%.1f h", h)
	end
	return string.format("%.0f h", h)
end

-- one markdown table row from its cells
local function row(cells: { string }): string
	return "| " .. table.concat(cells, " | ") .. " |"
end

local function zoneRows(cat, biomeId: string, area: string)
	local q = rates(cat, biomeId, area)
	local list = {}
	for _, sp in cat do
		if sp.biome == biomeId and (q[sp.id] or 0) > 0 then
			table.insert(list, sp)
		end
	end
	local reachable = #list
	local all, tierCount = {}, table.create(#Rarities.list, 0)
	for _, sp in cat do
		if sp.biome == biomeId then
			table.insert(all, sp)
			local t = Rarities.byId[sp.rarity].tier
			tierCount[t] += 1
		end
	end
	local function qsUpTo(maxTier: number)
		local qs = {}
		for _, sp in list do
			if Rarities.byId[sp.rarity].tier <= maxTier then
				table.insert(qs, q[sp.id])
			end
		end
		return qs
	end
	local qsAll = qsUpTo(9)
	local minQ, maxQ = math.huge, 0
	for _, sp in list do
		minQ = math.min(minQ, q[sp.id])
		maxQ = math.max(maxQ, q[sp.id])
	end
	local rate = CATCHES_PER_HOUR[biomeId]
	return {
		count = #all,
		reachable = reachable,
		tiers = tierCount,
		q = q,
		minQ = minQ,
		maxQ = maxQ,
		-- the zone milestones (Economy.ALBUM_BIOME_BONUS: 5 / 10 / 15 found)
		m5 = median(qsAll, math.min(5, #qsAll)),
		m10 = median(qsAll, math.min(10, #qsAll)),
		m15 = median(qsAll, math.min(15, #qsAll)),
		mRare = median(qsUpTo(3), #qsUpTo(3)),
		mEpic = median(qsUpTo(4), #qsUpTo(4)),
		mAll = median(qsAll, #qsAll),
		eAll = mean(qsAll, #qsAll),
		rate = rate,
	}
end

local function tiersText(t): string
	local parts = {}
	for i, n in t do
		if n > 0 then
			table.insert(parts, `{n}{TIER_SHORT[i]}`)
		end
	end
	return table.concat(parts, " ")
end

local function report(label: string, cat)
	print(`### {label}: {#cat} species`)
	print("")
	print(
		"| Zone | Species | Tiers | Per-species chance of a new block, min / max | 5 / 10 / 15 found (median, hours) | 10 found (median) | Every C-R (median) | Every C-E (median) | Every species (median / mean) |"
	)
	print("|---|---|---|---|---|---|---|---|---|")
	local rows = {}
	for _, b in Biomes.list do
		local areas = if b.id == "sanctum" then { "outer", "inner" } else { "" }
		for _, area in areas do
			local r = zoneRows(cat, b.id, area)
			rows[b.id .. area] = r
			local h = function(x)
				return `{fmtBlocks(x)} blocks, {fmtHours(x / r.rate)}`
			end
			local name = b.id .. (if area ~= "" then ` ({area})` else "")
			local here = if r.reachable < r.count then ` ({r.reachable} here)` else ""
			print(row({
				name,
				`{r.count}{here}`,
				tiersText(r.tiers),
				string.format("%.4f %% / %.2f %%", r.minQ * 100, r.maxQ * 100),
				`{fmtHours(r.m5 / r.rate)} / {fmtHours(r.m10 / r.rate)} / {fmtHours(r.m15 / r.rate)}`,
				h(r.m10),
				h(r.mRare),
				h(r.mEpic),
				`{h(r.mAll)} / {fmtBlocks(r.eAll)}`,
			}))
		end
	end
	print("")
	-- zone milestones reached while the free profile is still in the zone (Poissonized, its catches)
	print("Zone milestones (5 / 10 / 15 found) using the historical rev 144 free profile's times and catches, and the")
	print("expected income bonus at the current rates (outer Scar only).")
	print("")
	print("| Zone | Hours in zone | Catches | P(5) | P(10) | P(15) | Expected bonus |")
	print("|---|---|---|---|---|---|---|")
	local total = 0
	for _, b in Biomes.list do
		local r = rows[b.id .. (if b.id == "sanctum" then "outer" else "")]
		local qs = {}
		for _, sp in cat do
			if sp.biome == b.id and (r.q[sp.id] or 0) > 0 then
				table.insert(qs, r.q[sp.id])
			end
		end
		local blocks = HOURS_IN_ZONE[b.id] * r.rate
		local ps, bonus = {}, 0
		for _, m in MILESTONES do
			local p = if #qs >= m.at then atLeast(qs, m.at, blocks) else 0
			table.insert(ps, string.format("%.2f", p))
			bonus += p * m.bonus
		end
		total += bonus
		local hours = fmtHours(HOURS_IN_ZONE[b.id])
		local pct = string.format("+%.1f %%", bonus * 100)
		print(row({ b.id, hours, string.format("%.0f", blocks), ps[1], ps[2], ps[3], pct }))
	end
	print(`| all | | | | | | +{string.format("%.1f", total * 100)} % |`)
	print("")
	return rows
end

-- Checks on the data (the Config/Pets rules a registration must keep): `list` is checked against the rest
-- of Config/Pets (with --add: the added species; without: every species, BST-00-AC2), `cat` is the whole
-- catalogue for the tier rule.
local function dataChecks(list, cat): string
	local problems = {}
	local names, dexes = {}, {}
	local own = {}
	for _, x in list do
		own[x.id] = true
	end
	for _, sp in Pets.list do
		if not own[sp.id] then
			names[string.lower(sp.name)] = sp.id
			dexes[sp.dex] = sp.id
		end
	end
	for _, x in list do
		if names[string.lower(x.name)] then
			table.insert(problems, `{x.id}: name {x.name} taken`)
		end
		names[string.lower(x.name)] = x.id
		if #x.dex > 120 then
			table.insert(problems, `{x.id}: dex {#x.dex} characters (at most 120)`)
		end
		-- the new species keep to letters and . , ' - ! ? (BESTIARY-148); the game's rule (tests/Album.spec
		-- ALB-01 rev 42 dex) is printable ASCII, which older entries use (a colon)
		local plain = if own[x.id] and addFile then "[^%w%s%.,'%-!?]" else "[^\32-\126]"
		if string.find(x.dex, plain) then
			table.insert(problems, `{x.id}: dex has a character outside plain ASCII text`)
		end
		if dexes[x.dex] then
			table.insert(problems, `{x.id}: dex repeats {dexes[x.dex]}`)
		end
		dexes[x.dex] = x.id
	end
	for _, x in list do
		local lower = string.lower(x.dex)
		for name, id in names do
			if id ~= x.id and #name > 3 and string.find(lower, name, 1, true) then
				table.insert(problems, `{x.id}: dex names {id}`)
			end
		end
	end
	-- every tier of every zone keeps a species without conditions (ZON-04-AC1)
	for _, b in Biomes.list do
		for _, r in Rarities.list do
			local any, free = false, false
			for _, sp in cat do
				if sp.biome == b.id and sp.rarity == r.id then
					any = true
					free = free or sp.cond == nil
				end
			end
			if any and not free then
				table.insert(problems, `{b.id} {r.id}: no species without conditions`)
			end
		end
	end
	return if #problems == 0 then "OK" else table.concat(problems, "; ")
end

local base = baseCatalogue()
if not addFile then
	report("Catalogue (Config/Pets)", base)
	local own = dataChecks(Pets.list, base)
	print(`Data checks: {own}`)
	if own ~= "OK" then
		process.exit(1)
	end
	return
end
local after = withAdded(base, addFile)
local before = if compare then report("Before (Config/Pets)", base) else nil
local rows = report(`After (+ {addFile})`, after)

-- per new species: its chance of a new block of its zone (time-averaged, its part for the Scar)
local data = serde.decode("json", fs.readFile(addFile))
print("### New species: chance of a new block of its zone (time-averaged over day, night and Aurora Night)")
print("")
print("| # | Species | Zone | Rarity | Chance | Condition |")
print("|---|---|---|---|---|---|")
for _, x in data.species do
	local key = x.zone
		.. (if x.zone == "sanctum" then (if x.cond and x.cond.area == "inner" then "inner" else "outer") else "")
	local q = rows[key].q[x.id] or 0
	local cond = if x.cond and x.cond.time
		then x.cond.time .. " only"
		elseif x.cond and x.cond.area then "inner part only"
		else ""
	print(`| {x.n} | {x.name} | {x.zone} | {x.rarity} | {string.format("%.4f %%", q * 100)} | {cond} |`)
end
print("")

if before then
	print("### Change per zone (median blocks to see every species up to Epic, and every species)")
	print("")
	print("| Zone | Species before -> after | C-E before -> after | All before -> after |")
	print("|---|---|---|---|")
	for _, b in Biomes.list do
		local areas = if b.id == "sanctum" then { "outer", "inner" } else { "" }
		for _, area in areas do
			local r0, r1 = before[b.id .. area], rows[b.id .. area]
			print(row({
				b.id .. (if area ~= "" then ` ({area})` else ""),
				`{r0.count} -> {r1.count}`,
				`{fmtHours(r0.mEpic / r0.rate)} -> {fmtHours(r1.mEpic / r1.rate)}`,
				`{fmtHours(r0.mAll / r0.rate)} -> {fmtHours(r1.mAll / r1.rate)}`,
			}))
		end
	end
	print("")
end

local checks = dataChecks(data.species, after)
print(`Data checks: {checks}`)
if checks ~= "OK" then
	process.exit(1)
end
