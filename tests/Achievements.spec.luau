--!strict
-- ACH-01 / ZON-03 achievements (GAME_SPEC R28, R23, §4 Achievements, §5; spec rev 111; content
-- design/ACHIEVEMENTS.md). Pure, runs offline: `lune run tools/sim/run_specs.luau Achievements.spec`.
--
-- ZON-03-AC1: the 61 zone rows in the content order (6/7/7/7/8/8/9/9); the 36 Field Notes keep their
-- ids, rules and Coins; every zone row is done exactly at its rule (one event or one count below and
-- at it), never before its zone is unlocked; rewards land in the profile; rows of an unbuilt mechanic
-- are not listed, never progress and appear when their flag flips.
-- ACH-01-AC1: ids unique, <= 40, one rule and one reward per tier; each of the 53 titles rewards
-- exactly one tier (rev 111's 50 + rev 110 Starstruck, Integration 4 + rev 147 Core Warden, COR-02);
-- the 26 general rows and 55 tiers (spec rev 168: Week of Thaws removed with the daily reward; was 26
-- and 55); title tiers done exactly when owned; counter tiers cascade; the four single general tiers
-- one below and at their threshold.
-- ACH-01-AC2: version 3 fixtures migrate to version 4 through the load path (no notes, done notes with
-- open counts, all 47 non-secret titles owned, unknown note ids, malformed noteCounts), load twice, never pay
-- Coins, keep every title; a version 3 server refuses version 4; the backfill grants met state tiers
-- once.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Achievements = require(Shared.Config.Achievements) :: any
local AchievementLogic = require(Shared.Logic.AchievementLogic) :: any
local StyleLogic = require(Shared.Logic.StyleLogic) :: any
local BeamLogic = require(Shared.Logic.BeamLogic) :: any
local TitleLogic = require(Shared.Logic.TitleLogic) :: any
local PurchaseLogic = require(Shared.Logic.PurchaseLogic) :: any
local Style = require(Shared.Config.Style) :: any
local Titles = require(Shared.Config.Titles) :: any
local PetsConfig = require(Shared.Config.Pets) :: any
local Biomes = require(Shared.Config.Biomes) :: any
local Rarities = require(Shared.Config.Rarities) :: any
local Archetypes = require(Shared.Config.Archetypes) :: any
local UiText = require(Shared.Config.UiText) :: any
local Server = game:GetService("ServerScriptService"):WaitForChild("Server")
local Migrate = require(Server:WaitForChild("Data"):WaitForChild("Migrate")) :: any
local Template = require(Server:WaitForChild("Data"):WaitForChild("Template")) :: any
local Secrets = require(Server:WaitForChild("Secrets"):WaitForChild("Catalogue")) :: any

-- design/ACHIEVEMENTS.md, in order.
local ZONE_IDS = {
	birch = { "birch.catch5", "birch.medium", "birch.sparkB", "birch.show4", "birch.night", "birch.found12" },
	amber = {
		"amber.dig",
		"amber.large",
		"amber.star2",
		"amber.titan",
		"amber.calm",
		"amber.low",
		"amber.found12",
	},
	coral = {
		"coral.shell",
		"coral.vanish",
		"coral.large",
		"coral.rare3",
		"coral.shell5",
		"coral.titan",
		"coral.found12",
	},
	pine = {
		"pine.night",
		"pine.large",
		"pine.sparkA",
		"pine.catch25",
		"pine.od",
		"pine.nightAll",
		"pine.found12",
	},
	forge = {
		"forge.overdrive",
		"forge.warm",
		"forge.large",
		"forge.epic",
		"forge.catch40",
		"forge.warm5",
		"forge.core",
		"forge.found12",
	},
	grotto = {
		"grotto.large",
		"grotto.epic2",
		"grotto.variant",
		"grotto.catch50",
		"grotto.star3",
		"grotto.legend",
		"grotto.core",
		"grotto.found12",
	},
	polar = {
		"polar.slide",
		"polar.slick",
		"polar.large",
		"polar.epic3",
		"polar.night",
		"polar.catch60",
		"polar.aurora",
		"polar.titan",
		"polar.found12",
	},
	sanctum = {
		"sanctum.rite",
		"sanctum.legendary",
		"sanctum.sparkS",
		"sanctum.large5",
		"sanctum.catch80",
		"sanctum.ray",
		"sanctum.rite5",
		"sanctum.core",
		"sanctum.found12",
	},
}
-- general rows: id -> tiers (design/ACHIEVEMENTS.md "General achievements")
local GENERAL: { { any } } = {
	{ "gen.freed", 6 },
	{ "gen.rarity", 5 },
	{ "gen.divine", 1 },
	{ "gen.looks", 4 },
	{ "gen.zones", 3 },
	{ "gen.species", 3 },
	{ "gen.albums", 3 },
	{ "gen.evolve", 2 },
	{ "gen.heater", 4 },
	{ "gen.trades", 2 },
	{ "gen.cores", 3 }, -- rev 147 Core Warden as the third tier (COR-02)
	{ "gen.comets", 3 }, -- rev 110 Starstruck as the third tier (Integration 4)
	{ "gen.helped", 2 },
	{ "gen.snowfall", 1 },
	{ "gen.warmFront", 1 },
	{ "gen.blizzard", 1 },
	{ "gen.aurora", 1 },
	{ "gen.brightEye", 1 },
	{ "gen.sparkScholar", 1 },
	{ "gen.pristine", 1 },
	{ "gen.gallery", 1 },
	{ "gen.pack", 1 },
	{ "gen.huddle", 1 },
	{ "gen.research", 1 },
	{ "gen.secrets", 2 },
	{ "gen.fairy", 1 },
}

-- every mechanic built (the "flag flipped" world)
local ALL_ON: { [string]: boolean } = {}
for k in Achievements.MECHANICS do
	ALL_ON[k] = true
end

local function deepCopy(v: any): any
	if type(v) ~= "table" then
		return v
	end
	local out = {}
	for k, x in v do
		out[k] = deepCopy(x)
	end
	return out
end

-- A profile with every zone unlocked (or only `zones`), nothing done.
local function profileWith(zones: { string }?): any
	local z = {}
	for _, b in Biomes.list do
		if zones == nil or table.find(zones, b.id) then
			z[b.id] = true
		end
	end
	return {
		zones = z,
		achievements = { done = {}, counts = {}, steps = {} },
		style = StyleLogic.empty(),
		titles = { owned = {}, equipped = "" },
		stats = { dailyClaims = 0 },
		album = {},
		pets = {},
		exhibit = {},
		followSlots = 1,
		bestiaryLevel = 0,
		huddles = {},
		emberZones = {},
		earnedItems = {},
		earnedStats = { got = {} },
		boosts = { heatUntil = 0, incomeUntil = 0 },
	}
end

local function speciesWhere(pred: (any) -> boolean): string
	for _, sp in PetsConfig.list do
		if pred(sp) then
			return sp.id
		end
	end
	error("no species matches")
end

local PHANTOM = speciesWhere(function(sp)
	return Archetypes.forSpecies(sp) == "phantom"
end)
local NOT_PHANTOM = speciesWhere(function(sp)
	return Archetypes.forSpecies(sp) ~= "phantom" and sp.conditions == nil
end)

local function rarityBelow(id: string): string
	local tier = Rarities.byId[id].tier
	return Rarities.list[tier - 1].id
end

local function hasTwist(value: string): boolean
	for _, sp in PetsConfig.list do
		if (sp :: any).twist == value then
			return true
		end
	end
	return false
end

-- An event that counts for an event rule of a row in `zone`, and one just below it.
local function events(rule: any, zone: string): (any, any?)
	local catch = {
		kind = "catch",
		zone = zone,
		sp = PetsConfig.byBiome[zone][1].id,
		rarity = "common",
		cls = "small",
		grade = 4,
		variant = "normal",
		night = false,
	}
	local function with(over: { [string]: any }): any
		local e = table.clone(catch)
		for k, v in over do
			e[k] = v
		end
		return e
	end
	local k = rule.kind
	if k == "catch" then
		return catch, with({ zone = if zone == "birch" then "amber" else "birch" })
	elseif k == "thaw" then
		return with({ cls = rule.classes[1] }), with({ cls = "small" })
	elseif k == "rarity" then
		return with({ rarity = rule.rarity }), with({ rarity = rarityBelow(rule.rarity) })
	elseif k == "spark" then
		return with({ grade = rule.grade }), with({ grade = rule.grade - 1 })
	elseif k == "variant" then
		return with({ variant = "frost" }), with({ variant = "normal" })
	elseif k == "nightSpecies" then
		return with({ sp = "pine_bat" }), with({ sp = "striped_skunk" })
	elseif k == "archetype" then
		return with({ sp = PHANTOM }), with({ sp = NOT_PHANTOM })
	elseif k == "evolve" then
		return { kind = "evolve", stars = rule.stars }, { kind = "evolve", stars = rule.stars - 1 }
	elseif k == "night" then
		return with({ night = true }), with({ night = false })
	elseif k == "shell" or k == "warm" or k == "rite" or k == "slick" then
		return with({ [k] = true }), catch
	elseif k == "overdrive" or k == "ray" then
		return { kind = k, zone = zone }, catch
	elseif k == "mode" then
		local other = if rule.value == "normal" then "low" else "normal"
		return with({ mode = rule.value }), with({ mode = other })
	elseif k == "calm" then
		-- R42: the attempt's peak overheat under half; at half it does not count
		return with({ peak = 0.3 }), with({ peak = Achievements.CALM_BELOW })
	elseif k == "condSpecies" then
		return with({ sp = "aurora_reindeer" }), with({ sp = NOT_PHANTOM })
	elseif k == "twist" then
		return with({ sp = speciesWhere(function(sp)
			return (sp :: any).twist == rule.value
		end) }),
			with({
				sp = speciesWhere(function(sp)
					return sp.biome == zone and (sp :: any).twist ~= rule.value
				end),
			})
	end
	error(`no fixture for kind {k}`)
end

-- Sets a profile's state quantity for a state rule of a row in `zone` to exactly `n`.
local function setState(p: any, rule: any, zone: string?, n: number)
	local k = rule.kind
	if k == "show" then
		p.pets, p.exhibit = {}, {}
		for i = 1, n do
			p.pets[`p{i}`] = { id = `p{i}`, sp = "birch_fawn" }
			p.exhibit[tostring(i)] = `p{i}`
		end
		p.exhibit["99"] = "ghost" -- not an owned pet: never counted
	elseif k == "found" then
		p.album = {}
		local list = PetsConfig.byBiome[rule.zone or zone]
		for i = 1, n do
			p.album[list[i].id] = { d = true, v = {} }
		end
		-- another zone's species never count
		local other = if (rule.zone or zone) == "birch" then "amber" else "birch"
		p.album[PetsConfig.byBiome[other][1].id] = { d = true, v = {} }
	elseif k == "foundSet" then
		p.album = {}
		for i = 1, n do
			p.album[rule.species[i]] = { d = true, v = {} }
		end
	elseif k == "stat" then
		local v = rule.value
		if v == "followSlots" then
			p.followSlots = n
		elseif v == "research" then
			p.bestiaryLevel = n
		elseif v == "huddles" then
			p.huddles = { revealedOnly = { s = 1 } }
			for i = 1, n do
				p.huddles[`h{i}`] = { s = 1, f = 2 }
			end
		end
	else
		error(`no state fixture for {k}`)
	end
end

local function completes(list: { any }, id: string): boolean
	for _, c in list do
		if c.ach.id == id then
			return true
		end
	end
	return false
end

-- the load path of Data/PlayerData: supported, migrate and sanitise a copy
local function load(data: any): (any, { string })
	assert(Migrate.supported(data))
	local copy = deepCopy(data)
	Migrate.run(copy)
	return copy, Migrate.sanitize(copy)
end

-- A version 3 save as the live store holds it before rev 111.
local function v3(over: { [string]: any }?): any
	local d = deepCopy(Template)
	d.version = 3
	d.achievements = nil
	d.style = nil
	d.stats.dailyClaims = nil
	d.coins = 4321
	d.zones = { birch = true, amber = true, coral = true, pine = true }
	local changes: { [string]: any } = over or {}
	for k, v in changes do
		d[k] = v
	end
	return d
end

return function(t: any)
	-- ZON-03-AC1 -----------------------------------------------------------------------------------------

	t.test("ZON-03-AC1 61 zone rows in the content order: 6/7/7/7/8/8/9/9", function()
		t.expect(#Achievements.zone).toBe(61)
		local i = 0
		for _, b in Biomes.list do
			local want = ZONE_IDS[b.id]
			local rows = Achievements.byZone[b.id]
			t.expect(`{b.id}:{#rows}`).toBe(`{b.id}:{#want}`)
			for j, id in want do
				i += 1
				t.expect(`{b.id}[{j}]:{rows[j].id}`).toBe(`{b.id}[{j}]:{id}`)
				t.expect(Achievements.zone[i].id).toBe(id)
				t.expect(rows[j].scope).toBe("zone")
				t.expect(rows[j].zone).toBe(b.id)
				t.expect(#rows[j].tiers).toBe(1)
			end
		end
		-- names and how-to lines: short, plain ASCII (minimal text). Rev 147 (SCAR-01): how-to up to 52
		-- (was 48) for the Radiant Scar's longer name ("Catch a Legendary or better pet in the Radiant
		-- Scar", 51); the row wraps its how-to (AchievementsLayout)
		for _, a in Achievements.list do
			local name = UiText.achievements.names[a.id]
			t.expect(`{a.id} name:{type(name) == "string" and #name <= 24 and string.find(name, "[^\32-\126]") == nil}`)
				.toBe(`{a.id} name:true`)
			for tier = 1, #a.tiers do
				local how = AchievementLogic.how(a, tier)
				t.expect(`{a.id} how:{#how > 0 and #how <= 52 and string.find(how, "[^\32-\126]") == nil}`)
					.toBe(`{a.id} how:true`)
			end
		end
	end)

	t.test(
		"ZON-03-AC1 the 36 Field Notes keep their ids, rules and Coins (rev 136: Birch 20, Polar 24B, Sanctuary 720B)",
		function()
			local coinsRows = 0
			for _, a in Achievements.zone do
				coinsRows += if a.tiers[1].reward.kind == "coins" then 1 else 0
			end
			t.expect(coinsRows).toBe(36)
			-- ACH-02 removed Config/Notes with the Field Notes panel: the carried ids are frozen here, in
			-- the order of the rev 39 notes, with the Coins each zone's note pays at the rev 122 prices
			-- (AchievementLogic.coins: 2 % of the next zone's unlock, as the Field Notes paid)
			local CARRIED = {
				"birch.catch5",
				"birch.medium",
				"birch.sparkB",
				"amber.dig",
				"amber.large",
				"amber.star2",
				"coral.shell",
				"coral.vanish",
				"coral.large",
				"coral.rare3",
				"pine.night",
				"pine.large",
				"pine.sparkA",
				"pine.catch25",
				"forge.overdrive",
				"forge.warm",
				"forge.large",
				"forge.epic",
				"forge.catch40",
				"grotto.large",
				"grotto.epic2",
				"grotto.variant",
				"grotto.catch50",
				"grotto.star3",
				"polar.slide",
				"polar.slick",
				"polar.large",
				"polar.epic3",
				"polar.night",
				"polar.catch60",
				"sanctum.rite",
				"sanctum.legendary",
				"sanctum.sparkS",
				"sanctum.large5",
				"sanctum.catch80",
				"sanctum.ray",
			}
			local ZONE_COINS = {
				birch = 20,
				amber = 560,
				coral = 13e3,
				pine = 600e3,
				forge = 38e6,
				grotto = 1.1e9,
				polar = 24e9,
				sanctum = 720e9,
			}
			t.expect(#CARRIED).toBe(36)
			local carried: { [string]: boolean } = {}
			for _, id in CARRIED do
				carried[id] = true
				local a = Achievements.byId[id]
				t.expect(`{id} exists:{a ~= nil}`).toBe(`{id} exists:true`)
				t.expect(`{id}:{a.tiers[1].reward.kind}`).toBe(`{id}:coins`)
				t.expect(`{id} coins:{AchievementLogic.coins(a)}`).toBe(`{id} coins:{ZONE_COINS[a.zone :: string]}`)
			end
			-- rev 205 prices: 2 % of Amber 1,000, of the Sanctuary 1.2T, and the Sanctuary x 30 x 2 %
			-- (rev 129: birch 26, amber 540, coral 13K, pine 280K, forge 9.8M, grotto 300M, polar 7.2B, sanctum 220B)
			-- (rev 122: pine 320K, forge 13M, grotto 360M, polar 9.6B, sanctum 290B)
			t.expect(AchievementLogic.coins(Achievements.byId["birch.catch5"])).toBe(20)
			t.expect(AchievementLogic.coins(Achievements.byId["polar.slide"])).toBe(24e9)
			t.expect(AchievementLogic.coins(Achievements.byId["sanctum.ray"])).toBe(720e9)
			-- every other row pays no Coins (beam, decor or, rev 151, Income Rush where an Ember was)
			for _, a in Achievements.zone do
				if not carried[a.id] then
					local k = a.tiers[1].reward.kind
					t.expect(`{a.id}:{k == "beam" or k == "decor" or k == "boost"}`).toBe(`{a.id}:true`)
				end
			end
		end
	)

	t.test("ZON-03-AC1 every zone row is done exactly at its rule, never before, and once", function()
		for _, a in Achievements.zone do
			local rule = a.tiers[1].rule
			if rule.kind == "twist" and not hasTwist(rule.value) then
				continue -- no species carries that twist yet
			end
			local p = profileWith()
			if Achievements.EVENT_KINDS[rule.kind] then
				local yes, below = events(rule, a.zone)
				if below then
					local done = AchievementLogic.collect(p, below, ALL_ON)
					t.expect(`{a.id} below:{completes(done, a.id) or (p.achievements.counts[a.id] or 0) > 0}`)
						.toBe(`{a.id} below:false`)
				end
				for i = 1, rule.n - 1 do
					local done = AchievementLogic.collect(p, yes, ALL_ON)
					t.expect(`{a.id} after {i}:{completes(done, a.id)}`).toBe(`{a.id} after {i}:false`)
					t.expect(AchievementLogic.count(p, a)).toBe(i)
				end
				local done = AchievementLogic.collect(p, yes, ALL_ON)
				t.expect(`{a.id} done at {rule.n}:{completes(done, a.id)}`).toBe(`{a.id} done at {rule.n}:true`)
				t.expect(AchievementLogic.isDone(p, a.id)).toBe(false) -- collect never marks
				AchievementLogic.markDone(p, a, 1, rule.n)
				t.expect(p.achievements.done[a.id]).toBe(1)
				t.expect(p.achievements.counts[a.id]).toBe(nil)
				-- a retry, a duplicate or a rejoin (repair) never completes it again
				t.expect(completes((AchievementLogic.collect(p, yes, ALL_ON)), a.id)).toBe(false)
				AchievementLogic.repair(p)
				t.expect(AchievementLogic.isDone(p, a.id)).toBe(true)
				t.expect(completes((AchievementLogic.collect(p, yes, ALL_ON)), a.id)).toBe(false)
			else
				local need = AchievementLogic.need(rule)
				setState(p, rule, a.zone, need - 1)
				t.expect(`{a.id} below:{completes(AchievementLogic.due(p, ALL_ON), a.id)}`).toBe(`{a.id} below:false`)
				setState(p, rule, a.zone, need)
				t.expect(`{a.id} at:{completes(AchievementLogic.due(p, ALL_ON), a.id)}`).toBe(`{a.id} at:true`)
				AchievementLogic.markDone(p, a, 1)
				t.expect(`{a.id} once:{completes(AchievementLogic.due(p, ALL_ON), a.id)}`).toBe(`{a.id} once:false`)
			end
		end
	end)

	t.test("INV-01 every earned item crosses its threshold once and survives reload with an active boost", function()
		local vouchers = require(Shared.Config.Vouchers)
		local seen = 0
		local now = os.time()
		for _, ach in Achievements.list do
			for i, tier in ach.tiers do
				if tier.reward.kind ~= "boost" then
					continue
				end
				local p: any = deepCopy(Template)
				p.zones = profileWith().zones
				p.boosts.incomeUntil = now + 14100
				local need = AchievementLogic.need(tier.rule)
				local key = assert(vouchers.rushByMinutes[tier.reward.minutes], "Missing Rush duration")
				local function due(): boolean
					for _, c in AchievementLogic.due(p, ALL_ON) do
						if c.ach.id == ach.id and c.tier == i then
							return true
						end
					end
					return false
				end
				setState(p, tier.rule, ach.zone, need - 1)
				t.expect(due()).toBe(false)
				setState(p, tier.rule, ach.zone, need)
				t.expect(`{ach.id} {i} due {due()}`).toBe(`{ach.id} {i} due true`)
				AchievementLogic.markDone(p, ach, i)
				AchievementLogic.applyReward(p, ach, tier.reward, now)
				t.expect(due()).toBe(false)
				p = load(p)
				setState(p, tier.rule, ach.zone, need)
				t.expect(due()).toBe(false)
				t.expect(p.achievements.done[ach.id]).toBe(i)
				t.expect(p.earnedItems[key]).toBe(1)
				t.expect(p.earnedStats.got[key]).toBe(1)
				t.expect(next(p.vouchers)).toBe(nil)
				t.expect(p.boosts.incomeUntil).toBe(now + 14100)
				seen += 1
			end
		end
		t.expect(seen).toBe(11)
	end)

	t.test("ZON-03-AC1 nothing counts or completes before its zone is unlocked, for every row", function()
		for _, a in Achievements.zone do
			local rule = a.tiers[1].rule
			if rule.kind == "twist" and not hasTwist(rule.value) then
				continue
			end
			local others: { string } = {}
			for _, b in Biomes.list do
				if b.id ~= a.zone then
					table.insert(others, b.id)
				end
			end
			local p = profileWith(others)
			if Achievements.EVENT_KINDS[rule.kind] then
				local yes = events(rule, a.zone)
				for _ = 1, rule.n + 1 do
					t.expect(`{a.id} locked:{completes((AchievementLogic.collect(p, yes, ALL_ON)), a.id)}`)
						.toBe(`{a.id} locked:false`)
				end
				t.expect(p.achievements.counts[a.id]).toBe(nil)
				-- unlocked: it needs all n events again
				p.zones[a.zone] = true
				for _ = 1, rule.n - 1 do
					t.expect(completes((AchievementLogic.collect(p, yes, ALL_ON)), a.id)).toBe(false)
				end
				t.expect(completes((AchievementLogic.collect(p, yes, ALL_ON)), a.id)).toBe(true)
			else
				setState(p, rule, a.zone, AchievementLogic.need(rule))
				t.expect(`{a.id} locked:{completes(AchievementLogic.due(p, ALL_ON), a.id)}`).toBe(`{a.id} locked:false`)
				p.zones[a.zone] = true
				t.expect(`{a.id} unlocked:{completes(AchievementLogic.due(p, ALL_ON), a.id)}`)
					.toBe(`{a.id} unlocked:true`)
			end
		end
		-- the view: a locked zone carries its row count only ("??????")
		local view = AchievementLogic.view(profileWith({ "birch" }), ALL_ON)
		t.expect(view.zones[1].open).toBe(true)
		t.expect(#view.zones[1].rows).toBe(6)
		local amber = view.zones[2]
		t.expect(amber.open).toBe(false)
		t.expect(amber.count).toBe(7)
		t.expect(amber.rows).toBe(nil)
		t.expect(amber.done).toBe(nil)
	end)

	t.test("ZON-03-AC1 rows of an unbuilt mechanic are not listed, never progress, and appear with the flag", function()
		local off = table.clone(ALL_ON)
		off.overheat = false
		off.modes = false
		local p = profileWith()
		local function listed(view: any, id: string): boolean
			for _, z in view.zones do
				local rows: { any } = z.rows or {}
				for _, row in rows do
					if row.id == id then
						return true
					end
				end
			end
			for _, row in view.general do
				if row.id == id then
					return true
				end
			end
			return false
		end
		local view = AchievementLogic.view(p, off)
		for _, id in { "amber.calm", "amber.low", "pine.od" } do
			t.expect(`{id} hidden:{listed(view, id)}`).toBe(`{id} hidden:false`)
		end
		t.expect(view.zones[2].count).toBe(5) -- Amber without its two rows
		local calm = events(Achievements.byId["amber.calm"].tiers[1].rule, "amber")
		local low = events(Achievements.byId["amber.low"].tiers[1].rule, "amber")
		for _ = 1, 6 do
			AchievementLogic.collect(p, calm, off)
			AchievementLogic.collect(p, low, off)
		end
		t.expect(p.achievements.counts["amber.calm"]).toBe(nil)
		t.expect(AchievementLogic.isDone(p, "amber.low")).toBe(false)
		-- the flag flips: listed, counts
		view = AchievementLogic.view(p, ALL_ON)
		t.expect(listed(view, "amber.calm") and listed(view, "amber.low") and listed(view, "pine.od")).toBe(true)
		AchievementLogic.collect(p, calm, ALL_ON)
		t.expect(p.achievements.counts["amber.calm"]).toBe(1)
		-- the shipped flags: power modes and the overheat meter are not built yet (OVH-01, OVH-02); huddles are
		t.expect(Achievements.MECHANICS.overheat).toBe(false)
		t.expect(Achievements.MECHANICS.modes).toBe(false)
		t.expect(Achievements.MECHANICS.huddles).toBe(true)
		-- secrets: the achievements flag and the titles flag move together (SEC-01 flips both)
		t.expect(Achievements.MECHANICS.secrets).toBe(Titles.LIVE.secrets)
	end)

	t.test("ZON-03-AC1 rewards: look worn only from the default, item in an empty home slot, Income Rush", function()
		local p = profileWith()
		local now = 1000000
		-- beam: the first look is worn (the player was on the heater's own); the second only owned
		local v1 =
			AchievementLogic.applyReward(p, Achievements.byId["birch.night"], { kind = "beam", id = "birchDawn" }, now)
		t.expect(v1.kind).toBe("beam")
		t.expect(v1.name).toBe("Birch Dawn")
		t.expect(p.style.beams.birchDawn).toBe(true)
		t.expect(p.style.beam).toBe("birchDawn")
		AchievementLogic.applyReward(p, nil, { kind = "beam", id = "lagoon" }, now)
		t.expect(p.style.beams.lagoon).toBe(true)
		t.expect(p.style.beam).toBe("birchDawn")
		-- decor: shown in its empty home slot; its slot-mate is owned but does not replace it
		AchievementLogic.applyReward(p, nil, { kind = "decor", id = "birchStump" }, now)
		t.expect(p.style.decor.birchStump).toBe(true)
		t.expect(p.style.shown.S1).toBe("birchStump")
		AchievementLogic.applyReward(p, nil, { kind = "decor", id = "mushroomTrio" }, now)
		t.expect(p.style.decor.mushroomTrio).toBe(true)
		t.expect(p.style.shown.S1).toBe("birchStump")
		-- a second grant of an owned item changes nothing
		local before = deepCopy(p.style)
		StyleLogic.grant(p, "decor", "birchStump")
		t.expect(p.style.shown.S1).toBe(before.shown.S1)
		-- rev 151 (owner: Embers removed): a zone's found12 row gives a 10 min Income Rush, Deep Research
		-- 15 min; no Ember is written anywhere
		local found12 = Achievements.byId["coral.found12"]
		local ev = AchievementLogic.applyReward(p, found12, found12.tiers[1].reward, now)
		t.expect(`{ev.kind}:{ev.minutes}`).toBe("boost:10")
		t.expect(p.boosts.incomeUntil).toBe(0)
		t.expect(p.earnedItems.incomeRush10).toBe(1)
		local q = profileWith({ "birch", "amber", "coral" })
		local research = Achievements.byId["gen.research"]
		local en = AchievementLogic.applyReward(q, research, research.tiers[1].reward, now)
		t.expect(`{en.kind}:{en.minutes}`).toBe("boost:15")
		t.expect(q.boosts.incomeUntil).toBe(0)
		t.expect(q.earnedItems.incomeRush15).toBe(1)
		t.expect(next(p.emberZones) == nil and next(q.emberZones) == nil).toBe(true)
		for _, a in Achievements.list do
			for _, tier in a.tiers do
				t.expect(`{a.id}:{tier.reward.kind ~= "ember"}`).toBe(`{a.id}:true`)
			end
		end
		-- every zone row's reward matches design/ACHIEVEMENTS.md's kind and target
		for _, a in Achievements.zone do
			local r = a.tiers[1].reward
			if r.kind == "beam" then
				t.expect(Style.lookById[r.id] ~= nil).toBe(true)
			elseif r.kind == "decor" then
				t.expect(Style.itemById[r.id] ~= nil).toBe(true)
			end
		end
	end)

	t.test("ACH-01 Income Rush: bank items even at the cap", function()
		local p = profileWith()
		local now = 5000
		local gallery = Achievements.byId["gen.gallery"]
		local pack = Achievements.byId["gen.pack"]
		t.expect(gallery.tiers[1].reward.minutes).toBe(10)
		t.expect(pack.tiers[1].reward.minutes).toBe(15)
		AchievementLogic.applyReward(p, gallery, gallery.tiers[1].reward, now)
		t.expect(p.boosts.incomeUntil).toBe(0)
		t.expect(p.earnedItems.incomeRush10).toBe(1)
		-- running: added to its end (spec rev 168: Pack Leader, was Week of Thaws)
		AchievementLogic.applyReward(p, pack, pack.tiers[1].reward, now + 100)
		t.expect(p.boosts.incomeUntil).toBe(0)
		t.expect(p.earnedItems.incomeRush15).toBe(1)
		-- expired long ago: from now
		p.boosts.incomeUntil = 10
		AchievementLogic.applyReward(p, pack, pack.tiers[1].reward, now)
		t.expect(p.boosts.incomeUntil).toBe(10)
		t.expect(p.earnedItems.incomeRush15).toBe(2)
		-- the product cap
		p.boosts.incomeUntil = now + PurchaseLogic.BOOST_MAX_SECONDS - 60
		AchievementLogic.applyReward(p, pack, pack.tiers[1].reward, now)
		t.expect(p.boosts.incomeUntil).toBe(now + PurchaseLogic.BOOST_MAX_SECONDS - 60)
		t.expect(p.earnedItems.incomeRush15).toBe(3)
		-- eleven boosts in all, 10-15 min each: the rev 111 Full Gallery and Pack Leader (spec rev 168: Week
		-- of Thaws went with the daily reward), and (rev 151) the 8 found12 rows and Deep Research that gave
		-- an Ember
		local boosts = 0
		for _, a in Achievements.list do
			for _, tier in a.tiers do
				if tier.reward.kind == "boost" then
					boosts += 1
					t.expect(tier.reward.minutes >= 10 and tier.reward.minutes <= 15).toBe(true)
				end
			end
		end
		t.expect(boosts).toBe(11)
	end)

	-- ACH-01-AC1 -----------------------------------------------------------------------------------------

	t.test("ACH-01-AC1 ids unique and <= 40, one rule and one reward per tier; 26 general rows, 55 tiers", function()
		local seen: { [string]: boolean } = {}
		local tiers = 0
		for _, a in Achievements.list do
			t.expect(seen[a.id]).toBe(nil)
			seen[a.id] = true
			t.expect(#a.id <= 40).toBe(true)
			t.expect(#a.tiers >= 1 and #a.tiers <= 6).toBe(true)
			for _, tier in a.tiers do
				t.expect(type(tier.rule.kind)).toBe("string")
				t.expect(type(tier.reward.kind)).toBe("string")
			end
		end
		for _, s in Secrets.list do
			t.expect(seen[s.id]).toBe(nil)
			seen[s.id] = true
			t.expect(#s.id <= 40).toBe(true)
		end
		t.expect(#Achievements.general).toBe(26)
		for i, want in GENERAL do
			local a = Achievements.general[i]
			t.expect(`{i}:{a.id}:{#a.tiers}`).toBe(`{i}:{want[1]}:{want[2]}`)
			t.expect(a.scope).toBe("general")
			tiers += #a.tiers
		end
		t.expect(tiers).toBe(55)
		-- the secret general rows
		for _, id in { "gen.divine", "gen.aurora", "gen.pristine", "gen.fairy" } do
			t.expect(Achievements.byId[id].secret).toBe(true)
		end
		-- 14 secrets: 12 single and two chains of 4 and 3 steps
		t.expect(#Secrets.list).toBe(14)
		t.expect(Secrets.byId["sec.lanternPath"].steps).toBe(4)
		t.expect(Secrets.byId["sec.starStones"].steps).toBe(3)
	end)

	t.test("ACH-01-AC1 each of the 53 titles rewards exactly one tier", function()
		t.expect(#Titles.list).toBe(53)
		local rewarded: { [string]: number } = {}
		for _, a in Achievements.list do
			for _, tier in a.tiers do
				if tier.reward.kind == "title" then
					rewarded[tier.reward.id] = (rewarded[tier.reward.id] or 0) + 1
					t.expect(tier.rule.kind).toBe("title")
					t.expect(tier.rule.value).toBe(tier.reward.id)
				end
			end
		end
		for _, s in Secrets.list do
			if s.reward and s.reward.kind == "title" then
				rewarded[s.reward.id] = (rewarded[s.reward.id] or 0) + 1
			end
		end
		for _, title in Titles.list do
			t.expect(`{title.id}:{rewarded[title.id] or 0}`).toBe(`{title.id}:1`)
		end
		for id in rewarded do
			t.expect(Titles.byId[id] ~= nil).toBe(true)
		end
		-- the four new titles
		for _, id in { "wanderer", "secretKeeper", "lanternKeeper", "starReader" } do
			t.expect(Titles.byId[id] ~= nil and Titles.byId[id].needs == "secrets").toBe(true)
		end
	end)

	t.test("ACH-01-AC1 a title tier is done exactly when the title is owned; counter tiers cascade", function()
		local p = profileWith()
		for _, a in Achievements.general do
			for i, tier in a.tiers do
				if tier.rule.kind == "title" then
					t.expect(AchievementLogic.tierDone(p, a, i)).toBe(false)
				end
			end
		end
		-- earned by rule but not owned: not done (the grant is Systems/Titles')
		local freed = Achievements.byId["gen.freed"]
		p.stats.freed = 120
		t.expect(AchievementLogic.tierDone(p, freed, 1)).toBe(false)
		-- a counter past three thresholds: three titles at once, each once; the row's tiers 1..3 done
		local earned = TitleLogic.newlyEarned(p)
		for _, id in { "firstThaw", "thawApprentice", "iceBreaker" } do
			t.expect(table.find(earned, id) ~= nil).toBe(true)
			p.titles.owned[id] = true
		end
		t.expect(table.find(earned, "frostMelter")).toBe(nil)
		t.expect(AchievementLogic.doneCount(p, freed)).toBe(3)
		t.expect(AchievementLogic.nextTier(p, freed)).toBe(4)
		t.expect(#TitleLogic.newlyEarned(p) == 0 or table.find(TitleLogic.newlyEarned(p), "iceBreaker") == nil)
			.toBe(true)
		local have, need = AchievementLogic.progress(p, freed, 4)
		t.expect(have).toBe(120)
		t.expect(need).toBe(500)
		-- title tiers are never completed by collect or due, and never saved in achievements
		AchievementLogic.collect(p, { kind = "catch", zone = "birch", sp = "birch_fawn" }, ALL_ON)
		for _, c in AchievementLogic.due(p, ALL_ON) do
			t.expect(c.ach.tiers[c.tier].rule.kind ~= "title").toBe(true)
		end
		t.expect(p.achievements.done["gen.freed"]).toBe(nil)
		-- out of order: owning Golden Touch only is tier 2 done, tier 1 open
		local looks = Achievements.byId["gen.looks"]
		p.titles.owned.goldenTouch = true
		local row = nil
		for _, r in AchievementLogic.view(p, ALL_ON).general do
			if r.id == "gen.looks" then
				row = r
			end
		end
		t.expect(row ~= nil).toBe(true)
		t.expect(row.pips[1]).toBe(false)
		t.expect(row.pips[2]).toBe(true)
		t.expect(row.tier).toBe(1)
		t.expect(AchievementLogic.doneCount(p, looks)).toBe(1)
		-- a secret general row is a "?" until its title is owned
		local function generalRow(prof: any, id: string): any
			local i = 0
			for _, a in Achievements.general do
				if AchievementLogic.live(a, ALL_ON) then
					i += 1
					if a.id == id then
						return AchievementLogic.view(prof, ALL_ON).general[i]
					end
				end
			end
			return nil
		end
		t.expect(generalRow(p, "gen.divine").hidden).toBe(true)
		t.expect(generalRow(p, "gen.divine").id).toBe(nil)
		p.titles.owned.beyondTheIce = true
		t.expect(generalRow(p, "gen.divine").id).toBe("gen.divine")
	end)

	t.test("ACH-01-AC1 single general tiers one below and at: gallery, pack, huddle, research", function()
		for _, id in { "gen.gallery", "gen.pack", "gen.huddle", "gen.research" } do
			local a = Achievements.byId[id]
			local rule = a.tiers[1].rule
			local p = profileWith()
			local need = AchievementLogic.need(rule)
			setState(p, rule, nil, need - 1)
			t.expect(`{id} below:{completes(AchievementLogic.due(p, ALL_ON), id)}`).toBe(`{id} below:false`)
			local have = AchievementLogic.progress(p, a, 1)
			t.expect(`{id} progress:{have}`).toBe(`{id} progress:{need - 1}`)
			setState(p, rule, nil, need)
			t.expect(`{id} at:{completes(AchievementLogic.due(p, ALL_ON), id)}`).toBe(`{id} at:true`)
		end
		-- spec rev 168 (owner 2026-12-10: the daily reward is removed): no Week of Thaws, no daily stat
		t.expect(Achievements.byId["gen.daily"]).toBe(nil)
		t.expect(Achievements.STATS.dailyClaims).toBe(nil)
		t.expect(Achievements.byId["gen.gallery"].tiers[1].rule.n).toBe(10)
		t.expect(Achievements.byId["gen.pack"].tiers[1].rule.n).toBe(5)
		t.expect(Achievements.byId["gen.research"].tiers[1].rule.n).toBe(4)
		-- Best Buddies is not listed and never completes while huddles are not live
		local off = table.clone(ALL_ON)
		off.huddles = false
		local p = profileWith()
		setState(p, Achievements.byId["gen.huddle"].tiers[1].rule, nil, 3)
		t.expect(completes(AchievementLogic.due(p, off), "gen.huddle")).toBe(false)
		for _, row in AchievementLogic.view(p, off).general do
			t.expect(row.id ~= "gen.huddle").toBe(true)
		end
		-- a revealed (not complete) huddle does not count
		local q = profileWith()
		q.huddles = { a = { s = 1 } }
		t.expect(AchievementLogic.quantity(q, Achievements.byId["gen.huddle"].tiers[1].rule)).toBe(0)
	end)

	t.test(
		'ACH-01 secrets: the view shows unfound built secrets as "?" only, found ones with name and reward',
		function()
			local p = profileWith()
			local list = {
				{ id = "sec.a", name = "A", reward = { kind = "beam", id = "wishwater" }, built = true },
				{ id = "sec.b", name = "B", reward = { kind = "decor", id = "toadStatue" }, built = true },
				{ id = "sec.c", name = "C", reward = { kind = "beam", id = "glacier" }, built = false },
			}
			t.expect(#AchievementLogic.view(p, ALL_ON, nil).secrets).toBe(0)
			local off = table.clone(ALL_ON)
			off.secrets = false
			t.expect(#AchievementLogic.view(p, off, list).secrets).toBe(0)
			p.achievements.done["sec.a"] = 1
			local v = AchievementLogic.view(p, ALL_ON, list)
			t.expect(#v.secrets).toBe(2) -- the unbuilt one is not listed
			t.expect(v.secrets[1].found).toBe(true)
			t.expect(v.secrets[1].name).toBe("A")
			t.expect(v.secrets[1].reward.name).toBe("Wishwater")
			t.expect(v.secrets[2].found).toBe(false)
			t.expect(v.secrets[2].name).toBe(nil)
			t.expect(v.secrets[2].reward).toBe(nil)
			-- TitleLogic: secrets found counts "sec." ids only
			p.achievements.done["birch.catch5"] = 1
			t.expect(TitleLogic.secretsFound(p)).toBe(1)
			t.expect(TitleLogic.secretFound(p, "sec.a")).toBe(true)
		end
	)

	-- ACH-01-AC2 -----------------------------------------------------------------------------------------

	t.test("ACH-01-AC2 version 3 fixtures migrate to version 4, pass sanitize and load twice", function()
		local allTitles: { [string]: boolean } = {}
		local count = 0
		for _, title in Titles.list do
			if title.needs ~= "secrets" and title.id ~= "sheWasAFairy" then -- legacy save predates fairies
				allTitles[title.id] = true
				count += 1
			end
		end
		t.expect(count).toBe(48) -- rev 147: + Core Warden (COR-02)
		local fixtures: { [string]: any } = {
			noNotes = v3({ notes = nil, noteCounts = nil }),
			emptyNotes = v3({ notes = {}, noteCounts = {} }),
			doneWithCounts = v3({
				notes = { ["birch.medium"] = true, ["amber.large"] = true, ["coral.shell"] = true },
				noteCounts = { ["birch.catch5"] = 3, ["pine.catch25"] = 10, ["coral.rare3"] = 2 },
			}),
			allTitles = v3({
				notes = { ["birch.catch5"] = true },
				noteCounts = {},
				titles = { owned = allTitles, equipped = "sunkeeper", backfilled = true },
			}),
			unknownIds = v3({
				notes = { ["birch.ghost"] = true, ["amber.large"] = false, ["birch.medium"] = 1, [7] = true },
				noteCounts = { ["birch.ghost"] = 2 },
			}),
			badCounts = v3({
				notes = { ["birch.medium"] = true },
				noteCounts = {
					["birch.catch5"] = 0 / 0,
					["birch.medium"] = 2, -- done: no count
					["coral.rare3"] = 99, -- at or over n (3): kept one short
					["pine.catch25"] = 2.5,
					["forge.catch40"] = -4,
					["sanctum.catch80"] = "12",
					[5] = 2,
				},
			}),
			countsNotTable = v3({ notes = "broken", noteCounts = "x" }),
		}
		for name, stored in fixtures do
			local coins = stored.coins
			local loaded, repaired = load(stored)
			t.expect(`{name} version:{loaded.version}`).toBe(`{name} version:{Migrate.CURRENT}`) -- 5 since spec rev 156 (the Core Ice stamp)
			t.expect(`{name} notes gone:{loaded.notes == nil and loaded.noteCounts == nil}`)
				.toBe(`{name} notes gone:true`)
			t.expect(type(loaded.achievements.done)).toBe("table")
			t.expect(type(loaded.achievements.counts)).toBe("table")
			t.expect(type(loaded.achievements.steps)).toBe("table")
			t.expect(loaded.style.beam).toBe("")
			t.expect(next(loaded.style.beams)).toBe(nil)
			t.expect(next(loaded.style.shown)).toBe(nil)
			t.expect(loaded.stats.dailyClaims).toBe(0)
			t.expect(`{name} coins:{loaded.coins}`).toBe(`{name} coins:{coins}`) -- the migration pays nothing
			for id in stored.titles.owned do
				t.expect(`{name} keeps {id}:{loaded.titles.owned[id] == true}`).toBe(`{name} keeps {id}:true`)
			end
			-- the stored table is untouched (the load works on a copy)
			t.expect(stored.version).toBe(3)
			-- a second load: same achievements, nothing repaired, still no Coins
			local again, repairedAgain = load(loaded)
			t.expect(`{name} second load repairs:{#repairedAgain}`).toBe(`{name} second load repairs:0`)
			t.expect(again.coins).toBe(coins)
			for id, tier in loaded.achievements.done do
				t.expect(again.achievements.done[id]).toBe(tier)
			end
			for id, n in loaded.achievements.counts do
				t.expect(again.achievements.counts[id]).toBe(n)
			end
			local _ = repaired
		end
		-- done notes are done zone achievements at tier 1; open counts carry over
		local d = load(fixtures.doneWithCounts)
		t.expect(d.achievements.done["birch.medium"]).toBe(1)
		t.expect(d.achievements.done["amber.large"]).toBe(1)
		t.expect(d.achievements.done["coral.shell"]).toBe(1)
		t.expect(d.achievements.counts["birch.catch5"]).toBe(3)
		t.expect(d.achievements.counts["pine.catch25"]).toBe(10)
		t.expect(d.achievements.counts["coral.rare3"]).toBe(2)
		-- a migrated done tier never completes (or pays) again; birch.catch5 at 3 of 5 needs 2 more
		local catch = { kind = "catch", zone = "birch", sp = "birch_fawn", rarity = "common", cls = "medium" }
		local first = AchievementLogic.collect(d, catch)
		t.expect(completes(first, "birch.medium")).toBe(false)
		t.expect(completes(first, "birch.catch5")).toBe(false)
		t.expect(d.achievements.counts["birch.catch5"]).toBe(4)
		t.expect(completes((AchievementLogic.collect(d, catch)), "birch.catch5")).toBe(true)
		-- Only the 48 titles present in this legacy save complete their tiers.
		local all = load(fixtures.allTitles)
		for _, a in Achievements.general do
			for i, tier in a.tiers do
				if tier.rule.kind == "title" then
					local want = allTitles[tier.rule.value :: string] == true
					t.expect(`{a.id}[{i}]:{AchievementLogic.tierDone(all, a, i)}`).toBe(`{a.id}[{i}]:{want}`)
				end
			end
		end
		t.expect(all.titles.equipped).toBe("sunkeeper")
		t.expect(all.achievements.done["birch.catch5"]).toBe(1)
		-- unknown ids and bad values are dropped
		local u = load(fixtures.unknownIds)
		t.expect(u.achievements.done["birch.ghost"]).toBe(nil)
		t.expect(u.achievements.done["amber.large"]).toBe(nil)
		t.expect(u.achievements.done["birch.medium"]).toBe(nil)
		t.expect(u.achievements.done[7]).toBe(nil)
		t.expect(u.achievements.counts["birch.ghost"]).toBe(nil)
		local b = load(fixtures.badCounts)
		t.expect(b.achievements.done["birch.medium"]).toBe(1)
		t.expect(b.achievements.counts["birch.catch5"]).toBe(nil)
		t.expect(b.achievements.counts["birch.medium"]).toBe(nil)
		t.expect(b.achievements.counts["coral.rare3"]).toBe(2)
		t.expect(b.achievements.counts["pine.catch25"]).toBe(nil)
		t.expect(b.achievements.counts["forge.catch40"]).toBe(nil)
		t.expect(b.achievements.counts["sanctum.catch80"]).toBe(nil)
		t.expect(b.achievements.counts[5]).toBe(nil)
		local c = load(fixtures.countsNotTable)
		t.expect(next(c.achievements.done)).toBe(nil)
		t.expect(next(c.achievements.counts)).toBe(nil)
	end)

	t.test("ACH-01-AC2 version handling: version 4 loads; a version 3 server refuses a version 4 profile", function()
		-- spec rev 133 (FOL-06 builds) was additive on 4; spec rev 156 (the Core Ice cooldown stamp) bumps to 5
		t.expect(Migrate.CURRENT).toBe(7)
		t.expect(Template.version).toBe(7)
		t.expect((Migrate.supported({ version = 4 }))).toBe(true)
		t.expect((Migrate.supported({ version = 5 }))).toBe(true)
		t.expect((Migrate.supported({ version = 8 }))).toBe(false)
		t.expect((Migrate.supported({ version = 6 }))).toBe(true)
		-- the version 3 server's check (the same function with its CURRENT)
		local current = Migrate.CURRENT
		Migrate.CURRENT = 3
		local ok, why = Migrate.supported({ version = 4 })
		Migrate.CURRENT = current
		t.expect(ok).toBe(false)
		t.expect(type(why)).toBe("string")
	end)

	t.test("ACH-01-AC2 the backfill grants each met state tier once and never Coins", function()
		-- no state tier pays Coins (a load can never pay), and the 36 Coins rows are all event rows
		for _, a in Achievements.list do
			for _, tier in a.tiers do
				if Achievements.STATE_KINDS[tier.rule.kind] then
					t.expect(`{a.id} pays Coins:{tier.reward.kind == "coins"}`).toBe(`{a.id} pays Coins:false`)
				end
			end
		end
		local stored = v3({ notes = { ["birch.medium"] = true }, noteCounts = {} })
		for _, sp in PetsConfig.byBiome.birch do
			stored.album[sp.id] = { d = true, v = {} }
		end
		stored.bestiaryLevel = 4
		stored.followSlots = 5
		stored.pets, stored.exhibit = {}, {}
		for i = 1, 10 do
			stored.pets[`p{i}`] = {
				id = `p{i}`,
				sp = "birch_fawn",
				sz = 1,
				va = "normal",
				stars = 1,
				lk = false,
				bd = false,
				src = "thaw",
				at = 1,
				sk = 5,
			}
			stored.exhibit[tostring(i)] = `p{i}`
		end
		local p = load(stored)
		local coins = p.coins
		-- what the server's quiet load check completes (Systems/Achievements.check): mark and grant
		local due = AchievementLogic.due(p)
		local ids: { [string]: boolean } = {}
		for _, c in due do
			ids[c.ach.id] = true
			t.expect(c.ach.tiers[c.tier].reward.kind ~= "coins").toBe(true)
			AchievementLogic.markDone(p, c.ach, c.tier, c.count)
			AchievementLogic.applyReward(p, c.ach, c.ach.tiers[c.tier].reward, 1000)
		end
		for _, id in { "birch.show4", "birch.found12", "gen.gallery", "gen.pack", "gen.research" } do
			t.expect(`{id}:{ids[id] == true}`).toBe(`{id}:true`)
		end
		t.expect(ids["amber.found12"]).toBe(nil) -- no Amber species found
		t.expect(p.coins).toBe(coins)
		t.expect(p.style.decor.birchStump).toBe(true)
		-- Full Gallery 10 + Pack Leader 15 + (rev 151) Birch Naturalist 10 + Deep Research 15
		t.expect(p.boosts.incomeUntil).toBe(0)
		t.expect(p.earnedItems.incomeRush10).toBe(2)
		t.expect(p.earnedItems.incomeRush15).toBe(2)
		t.expect(next(p.emberZones)).toBe(nil)
		-- once: nothing is due again, and a second load changes nothing
		t.expect(#AchievementLogic.due(p)).toBe(0)
		local again, repaired = load(p)
		t.expect(#repaired).toBe(0)
		t.expect(#AchievementLogic.due(again)).toBe(0)
		t.expect(again.coins).toBe(coins)
	end)

	t.test(
		"owner 2026-12-09: a removed beam look (Fern, Smoke Quartz) owned or worn loads safely, the default worn",
		function()
			t.expect(Style.lookById.fern).toBe(nil)
			t.expect(Style.lookById.smokeQuartz).toBe(nil)
			for _, worn in { "fern", "smokeQuartz", "glacier" } do
				local d = deepCopy(Template)
				d.style =
					{ beams = { fern = true, smokeQuartz = true, glacier = true }, beam = worn, decor = {}, shown = {} }
				-- found before their places went (saved ids: they stay found and count)
				d.achievements.done["sec.hollowLog"] = 1
				d.achievements.done["sec.lavaFall"] = 1
				local p, repaired = load(d)
				t.expect(table.find(repaired, "style.beams.fern") ~= nil).toBe(true)
				t.expect(table.find(repaired, "style.beams.smokeQuartz") ~= nil).toBe(true)
				t.expect(p.style.beams.fern).toBe(nil)
				t.expect(p.style.beams.smokeQuartz).toBe(nil)
				t.expect(p.style.beams.glacier).toBe(true)
				t.expect(`{worn}:{p.style.beam}`).toBe(`{worn}:{if worn == "glacier" then "glacier" else ""}`)
				t.expect(p.achievements.done["sec.hollowLog"]).toBe(1)
				t.expect(p.achievements.done["sec.lavaFall"]).toBe(1)
				t.expect(TitleLogic.secretsFound(p)).toBe(2)
				-- The launch view hides location secrets without erasing old finds.
				local live = AchievementLogic.view(p, nil, Secrets.list)
				t.expect(#live.secrets).toBe(if Achievements.MECHANICS.secrets then 12 else 0)
				if not Achievements.MECHANICS.secrets then
					for _, row in live.general do
						t.expect(row.id == "gen.secrets").toBe(false)
					end
				end
				local v = AchievementLogic.view(p, ALL_ON, Secrets.list)
				t.expect(#v.secrets).toBe(12)
				for _, sv in v.secrets do
					t.expect(sv.found).toBe(false)
				end
				-- a second load changes nothing more
				local _, again = load(p)
				t.expect(#again).toBe(0)
			end
			-- a removed id still on a player's BeamLook attribute draws the heater's own beam
			local src = BeamLogic.source(nil)
			t.expect(BeamLogic.withLook(src, "fern")).toBe(src)
			t.expect(BeamLogic.withLook(src, "smokeQuartz")).toBe(src)
			-- the removed secrets have no reward and cannot be found again (nothing to grant)
			for _, id in { "sec.hollowLog", "sec.lavaFall" } do
				t.expect(`{id}:{Secrets.byId[id].built}:{Secrets.byId[id].reward == nil}`).toBe(`{id}:false:true`)
			end
		end
	)

	t.test("ACH-01 repair: tiers clamped, title rows and unknown ids dropped, steps only for open chains", function()
		local p = profileWith()
		p.achievements.done = {
			["birch.catch5"] = 3, -- one tier: clamped to 1
			["gen.freed"] = 2, -- a title row: never saved
			["gen.gallery"] = 1.5, -- a single tier: floored to 1
			["gen.daily"] = 1, -- spec rev 168: a retired row (Week of Thaws) is an unknown id, dropped
			["nope"] = 1,
			["sec.wishingWell"] = 1,
			["sec.ghost"] = 1,
		}
		p.achievements.steps = { ["sec.lanternPath"] = 2, ["sec.starStones"] = 9, ["sec.wishingWell"] = 1 }
		p.achievements.backfilled = "yes"
		local fixed = AchievementLogic.repair(p, Secrets.byId)
		t.expect(#fixed > 0).toBe(true)
		t.expect(p.achievements.done["birch.catch5"]).toBe(1)
		t.expect(p.achievements.done["gen.freed"]).toBe(nil)
		t.expect(p.achievements.done["gen.gallery"]).toBe(1)
		t.expect(p.achievements.done["gen.daily"]).toBe(nil)
		t.expect(p.achievements.done.nope).toBe(nil)
		t.expect(p.achievements.done["sec.wishingWell"]).toBe(1)
		t.expect(p.achievements.done["sec.ghost"]).toBe(nil)
		t.expect(p.achievements.steps["sec.lanternPath"]).toBe(2)
		t.expect(p.achievements.steps["sec.starStones"]).toBe(2)
		t.expect(p.achievements.steps["sec.wishingWell"]).toBe(nil)
		t.expect(p.achievements.backfilled).toBe(nil)
		-- style: unknown and unowned ids dropped, a shown item only in its home slot
		p.style = {
			beams = { glacier = true, made = true },
			beam = "lagoon",
			decor = { birchStump = true, petBed = true },
			shown = { S1 = "birchStump", S3 = "petBed", S2 = "amberGeode" },
		}
		StyleLogic.repair(p)
		t.expect(p.style.beams.glacier).toBe(true)
		t.expect(p.style.beams.made).toBe(nil)
		t.expect(p.style.beam).toBe("")
		t.expect(p.style.shown.S1).toBe("birchStump")
		t.expect(p.style.shown.S3).toBe(nil)
		t.expect(p.style.shown.S2).toBe(nil)
	end)

	-- BST-00-AC6 (spec rev 148): the Will-o'-Wisp is Pine's fifth night species
	t.test("BST-00-AC6 pine.nightAll needs the 5 night species; a row earned with 4 stays earned", function()
		local a = Achievements.byId["pine.nightAll"]
		local rule = a.tiers[1].rule
		local night = {}
		for _, sp in PetsConfig.byBiome.pine do
			if sp.conditions and sp.conditions.time == "night" then
				table.insert(night, sp.id)
			end
		end
		table.sort(night)
		local listed = table.clone(rule.species)
		table.sort(listed)
		t.expect(table.concat(listed, ",")).toBe(table.concat(night, ","))
		t.expect(table.find(listed, "will_o_wisp") ~= nil).toBe(true)
		t.expect(AchievementLogic.need(rule)).toBe(5)
		t.expect(UiText.achievements.how["pine.nightAll"]).toBe("Find all 5 night species")
		local FOUR = { "pine_bat", "night_moth", "moon_owl", "midnight_puma" }
		local p = profileWith()
		for _, id in FOUR do
			p.album[id] = { d = true, v = { base = true } }
		end
		local have, need = AchievementLogic.progress(p, a, 1)
		t.expect(`{have}/{need}`).toBe("4/5")
		t.expect(completes(AchievementLogic.due(p, ALL_ON), a.id)).toBe(false)
		p.album.will_o_wisp = { d = true, v = { base = true } }
		t.expect(completes(AchievementLogic.due(p, ALL_ON), a.id)).toBe(true)
		-- a profile that earned it with the four before rev 148 keeps it (saved tier; repair keeps it)
		local old = profileWith()
		for _, id in FOUR do
			old.album[id] = { d = true, v = { base = true } }
		end
		old.achievements.done[a.id] = 1
		t.expect(AchievementLogic.isDone(old, a.id)).toBe(true)
		AchievementLogic.repair(old)
		t.expect(AchievementLogic.isDone(old, a.id)).toBe(true)
		t.expect(completes(AchievementLogic.due(old, ALL_ON), a.id)).toBe(false)
	end)

	-- BST-00-AC6: titles earned before rev 148 stay earned when a zone gains species
	t.test("BST-00-AC6 a title earned with the old Birch page stays owned and equippable", function()
		local birch = table.clone(PetsConfig.byBiome.birch)
		table.sort(birch, function(x: any, y: any): boolean
			return x.number < y.number
		end)
		t.expect(#birch).toBe(17)
		local p = profileWith()
		for i = 1, 15 do -- the release Birch page (#1-#15)
			p.album[birch[i].id] = { d = true, v = { base = true } }
		end
		-- the page is no longer complete (17 species), the title earned then stays owned
		t.expect(TitleLogic.biomesComplete(p)).toBe(0)
		p.titles.owned.albumKeeper = true
		p.titles.equipped = "albumKeeper"
		TitleLogic.repairProfile(p)
		t.expect(TitleLogic.owns(p, "albumKeeper")).toBe(true)
		t.expect((TitleLogic.canEquip(p, "albumKeeper"))).toBe(true)
		t.expect(table.find(TitleLogic.newlyEarned(p), "albumKeeper")).toBe(nil)
		-- the two new Birch species complete it again
		p.album.sproutling = { d = true, v = { base = true } }
		p.album.honey_queen = { d = true, v = { base = true } }
		t.expect(TitleLogic.biomesComplete(p)).toBe(1)
	end)
end
