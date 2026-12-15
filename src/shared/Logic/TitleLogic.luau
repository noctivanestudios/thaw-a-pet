--!strict
-- Title rules (GAME_SPEC R23, §4 Titles; QLT-02 Spark kinds, TTL-01 the rest, spec rev 46). Pure and
-- unit-tested with fixture profiles (tests/Titles.spec, tests/Qlt02.spec). Shared: the server grants
-- and equips (Systems/Titles), the client draws Collection -> Titles, the overhead tag and the chat
-- prefix from the same rules.
-- * earned(profile, title, event?): the title's rule holds now. Every rule reads a counter that never
--   goes down, so a title earned once stays earned; `profile.titles.owned` keeps it anyway (release,
--   trade and repairs never remove an owned title). `event` is accepted for event rules; the
--   catalogue has none (counters cover every event the spec lists).
-- * newlyEarned(profile): ids whose rule holds and that are not owned yet (catalogue order).
-- * canEquip(profile, id): "" clears; the id must be in the catalogue and owned.
-- * countCatch(stats, rarity, variant, weather): the catch counters titles read (Rewards.grant).
-- * repairProfile(data): load repair (Migrate.sanitize): broken counters, lower bounds for counters
--   added after the fact, the titles table. Never removes an owned title.
-- * view(profile): the Titles tab's cards: earned first, then unearned that are live and not secret.
-- * chatPrefix(id, prefix): the chat prefix in the title's rarity colour, rich text escaped.

local AlbumLogic = require(script.Parent.AlbumLogic)
local SparkLogic = require(script.Parent.SparkLogic)
local Biomes = require(script.Parent.Parent.Config.Biomes)
local Pets = require(script.Parent.Parent.Config.Pets)
local Rarities = require(script.Parent.Parent.Config.Rarities)
local Titles = require(script.Parent.Parent.Config.Titles)
local UiText = require(script.Parent.Parent.Config.UiText)
local WeatherData = require(script.Parent.Parent.Config.WeatherData)

local TitleLogic = {}

local MAX_COUNT = 2 ^ 53 - 1

-- Stat counters titles read; maps are keyed by rarity id, variant id and weather id.
TitleLogic.COUNTERS = { "freed", "fairyCatches", "fused", "star5", "trades", "coresJoined", "comets", "helped" }
TitleLogic.MAPS = { "byRarity", "byVariant", "weatherFreed" }

local VARIANTS: { [string]: boolean } = {}
for _, id in AlbumLogic.LOOKS do
	VARIANTS[id] = true
end
local WEATHERS: { [string]: boolean } = {}
for _, w in WeatherData.list do
	WEATHERS[w.id] = true
end

local function isCount(n: any): boolean
	return type(n) == "number" and n == n and n >= 0 and n == math.floor(n) and n <= MAX_COUNT
end

local function count(n: any): number
	return if isCount(n) then n else 0
end

local function statsOf(profile: any): any
	return if type(profile) == "table" and type(profile.stats) == "table" then profile.stats else nil
end

local function stat(profile: any, key: string): number
	local stats = statsOf(profile)
	return if stats then count(stats[key]) else 0
end

local function mapValue(profile: any, map: string, key: string?): number
	local stats = statsOf(profile)
	local m = if stats then stats[map] else nil
	if type(m) ~= "table" or key == nil then
		return 0
	end
	return count(m[key])
end

-- Catches at grade `from` or better (`stats.byGrade`, keys "1".."9").
function TitleLogic.catchesFrom(profile: any, from: number): number
	local stats = statsOf(profile)
	local byGrade = if stats then stats.byGrade else nil
	if type(byGrade) ~= "table" then
		return 0
	end
	local n = 0
	for g = math.max(1, from), SparkLogic.COUNT do
		n += count(byGrade[tostring(g)])
	end
	return n
end

-- Species whose best grade caught (`album[sp].b`) is `from` or better.
function TitleLogic.speciesFrom(profile: any, from: number): number
	local album = if type(profile) == "table" then profile.album else nil
	if type(album) ~= "table" then
		return 0
	end
	local n = 0
	for _, entry in album do
		if type(entry) == "table" and SparkLogic.isGrade(entry.b) and entry.b >= from then
			n += 1
		end
	end
	return n
end

-- Catches at rarity tier `from` or rarer (`stats.byRarity`).
function TitleLogic.rarityFrom(profile: any, from: number): number
	local n = 0
	for _, rarity in Rarities.list do
		if rarity.tier >= from then
			n += mapValue(profile, "byRarity", rarity.id)
		end
	end
	return n
end

-- Zones unlocked (only the catalogue's zones count).
function TitleLogic.zonesUnlocked(profile: any): number
	local zones = if type(profile) == "table" then profile.zones else nil
	if type(zones) ~= "table" then
		return 0
	end
	local n = 0
	for _, b in Biomes.list do
		if zones[b.id] == true then
			n += 1
		end
	end
	return n
end

function TitleLogic.speciesFound(profile: any): number
	return AlbumLogic.foundCount(if type(profile) == "table" then profile.album else nil)
end

-- Zones whose species are all discovered (the Sun Gate rays, R34).
function TitleLogic.biomesComplete(profile: any): number
	local found = AlbumLogic.foundByBiome(if type(profile) == "table" then profile.album else nil)
	local n = 0
	for _, b in Biomes.list do
		local all = Pets.byBiome[b.id]
		if all and #all > 0 and (found[b.id] or 0) >= #all then
			n += 1
		end
	end
	return n
end

-- Secrets found (rev 111, R28): `achievements.done` ids of the server's secret catalogue. They are the
-- only "sec." ids (Migrate.sanitize drops ids no catalogue knows), so no catalogue is needed here.
TitleLogic.SECRET_PREFIX = "sec."

local function doneMap(profile: any): { [any]: any }
	local a = if type(profile) == "table" then profile.achievements else nil
	local done = if type(a) == "table" then a.done else nil
	return if type(done) == "table" then done else {}
end

function TitleLogic.secretsFound(profile: any): number
	local n = 0
	for id, tier in doneMap(profile) do
		if
			type(id) == "string"
			and string.sub(id, 1, #TitleLogic.SECRET_PREFIX) == TitleLogic.SECRET_PREFIX
			and type(tier) == "number"
			and tier >= 1
		then
			n += 1
		end
	end
	return n
end

function TitleLogic.secretFound(profile: any, id: string?): boolean
	local tier = if type(id) == "string" then doneMap(profile)[id] else nil
	return type(tier) == "number" and tier >= 1
end

-- The quantity a rule measures (unknown kinds measure nothing).
function TitleLogic.quantity(profile: any, rule: Titles.Rule): number?
	local k = rule.kind
	if k == "freed" then
		return stat(profile, "freed")
	elseif k == "fairyCatches" then
		return stat(profile, "fairyCatches")
	elseif k == "rarity" then
		return TitleLogic.rarityFrom(profile, rule.from or 1)
	elseif k == "variant" then
		return mapValue(profile, "byVariant", rule.key)
	elseif k == "zones" then
		return TitleLogic.zonesUnlocked(profile)
	elseif k == "species" then
		return TitleLogic.speciesFound(profile)
	elseif k == "biomes" then
		return TitleLogic.biomesComplete(profile)
	elseif k == "evolutions" then
		return stat(profile, "fused")
	elseif k == "star5" then
		return stat(profile, "star5")
	elseif k == "heater" then
		local h = if type(profile) == "table" then profile.heater else nil
		return count(h)
	elseif k == "trades" then
		return stat(profile, "trades")
	elseif k == "cores" then
		return stat(profile, "coresJoined")
	elseif k == "comets" then
		return stat(profile, "comets")
	elseif k == "helped" then
		return stat(profile, "helped")
	elseif k == "weather" then
		return mapValue(profile, "weatherFreed", rule.key)
	elseif k == "gradeCatches" then
		return TitleLogic.catchesFrom(profile, rule.from or 1)
	elseif k == "speciesBest" then
		return TitleLogic.speciesFrom(profile, rule.from or 1)
	elseif k == "secrets" then
		return TitleLogic.secretsFound(profile)
	elseif k == "secret" then
		return if TitleLogic.secretFound(profile, rule.key) then 1 else 0
	end
	return nil
end

-- (have, need) for a title's rule; an unknown rule kind is never met.
function TitleLogic.progress(profile: any, title: Titles.Title): (number, number)
	local have = TitleLogic.quantity(profile, title.rule)
	if have == nil then
		return 0, math.huge
	end
	return have, title.rule.count
end

function TitleLogic.earned(profile: any, title: Titles.Title, _event: any?): boolean
	local have, need = TitleLogic.progress(profile, title)
	return have >= need
end

-- The owned set (`profile.titles.owned`), empty when missing.
function TitleLogic.ownedSet(profile: any): { [string]: any }
	local t = if type(profile) == "table" then profile.titles else nil
	local owned = if type(t) == "table" then t.owned else nil
	return if type(owned) == "table" then owned else {}
end

function TitleLogic.owns(profile: any, id: any): boolean
	return type(id) == "string" and TitleLogic.ownedSet(profile)[id] == true
end

-- Secret titles stay hidden until earned (by rule, or owned).
function TitleLogic.visible(profile: any, title: Titles.Title): boolean
	return not title.secret or TitleLogic.owns(profile, title.id) or TitleLogic.earned(profile, title)
end

-- Every title whose rule holds, in catalogue order.
function TitleLogic.earnedIds(profile: any): { string }
	local out = {}
	for _, t in Titles.list do
		if TitleLogic.earned(profile, t) then
			table.insert(out, t.id)
		end
	end
	return out
end

-- Titles whose rule holds and that the profile does not own yet, in catalogue order.
function TitleLogic.newlyEarned(profile: any, event: any?): { string }
	local owned = TitleLogic.ownedSet(profile)
	local out = {}
	for _, t in Titles.list do
		if owned[t.id] ~= true and TitleLogic.earned(profile, t, event) then
			table.insert(out, t.id)
		end
	end
	return out
end

-- TitleEquip's ownership check (the argument's type and length are checked by the remote's spec).
-- Returns (true) or (false, reason) with nothing changed.
function TitleLogic.canEquip(profile: any, id: any): (boolean, string?)
	if type(id) ~= "string" or #id > Titles.MAX_ID then
		return false, "args"
	end
	if id == "" then
		return true, nil
	end
	if Titles.byId[id] == nil then
		return false, "unknown title"
	end
	if not TitleLogic.owns(profile, id) then
		return false, "not earned"
	end
	return true, nil
end

-- The equipped title, when it is a catalogue title the profile owns.
function TitleLogic.equipped(profile: any): Titles.Title?
	local t = if type(profile) == "table" then profile.titles else nil
	local id = if type(t) == "table" then t.equipped else nil
	if type(id) == "string" and id ~= "" and TitleLogic.owns(profile, id) then
		return Titles.byId[id]
	end
	return nil
end

-- Counts one catch for the title counters (Rewards.grant, after `stats.freed`). Unknown keys are
-- not counted; the maps are created when missing.
function TitleLogic.countCatch(stats: any, rarity: any, variant: any, weather: any, chasedSpecies: string?)
	if type(stats) ~= "table" then
		return
	end
	local function bump(mapName: string, key: any, known: { [string]: any })
		if type(key) ~= "string" or known[key] == nil then
			return
		end
		local m = stats[mapName]
		if type(m) ~= "table" then
			m = {}
			stats[mapName] = m
		end
		m[key] = math.min(MAX_COUNT, count(m[key]) + 1)
	end
	local sp = if chasedSpecies then Pets.byId[chasedSpecies] else nil
	if sp and sp.plan == "heroine" then
		stats.fairyCatches = math.min(MAX_COUNT, count(stats.fairyCatches) + 1)
	end
	bump("byRarity", rarity, Rarities.byId)
	bump("byVariant", variant, VARIANTS)
	bump("weatherFreed", weather, WEATHERS)
end

-- Load repair (Migrate.sanitize, after the template fill). Returns the repaired field names.
-- * counters that are not whole numbers >= 0 become 0 (or their floor); map entries that are not
--   counts are dropped;
-- * once per profile (`titles.backfilled`), lower bounds for counters added after players had
--   progress (rev 46, dev data): a discovered species counts one catch of its rarity, a variant in
--   the album one catch of that variant, an owned 5-star pet one 5-star evolution. Counters only go
--   up. Later loads never raise them again, so a bought or traded pet cannot fill a counter;
-- * titles: a missing or broken table is rebuilt, entries that are not string ids are dropped,
--   a truthy owned value becomes true (an owned title is never removed, even when the catalogue no
--   longer lists it), and the equipped id is cleared unless it is an owned catalogue title.
function TitleLogic.repairProfile(data: any): { string }
	local repaired: { string } = {}
	local stats = statsOf(data)
	local backfilled = type(data.titles) == "table" and data.titles.backfilled == true
	if stats then
		for _, key in TitleLogic.COUNTERS do
			local v = stats[key]
			if v ~= nil and not isCount(v) then
				local finite = type(v) == "number" and v == v and v > 0
				stats[key] = if finite then math.min(MAX_COUNT, math.floor(v)) else 0
				table.insert(repaired, `stats.{key}`)
			end
		end
		for _, key in TitleLogic.MAPS do
			local m = stats[key]
			if m ~= nil and type(m) ~= "table" then
				stats[key] = {}
				table.insert(repaired, `stats.{key}`)
			elseif type(m) == "table" then
				for k, v in m do
					if type(k) ~= "string" or not isCount(v) then
						m[k] = nil
						table.insert(repaired, `stats.{key}[{tostring(k)}]`)
					end
				end
			end
		end
	end
	-- lower bounds from the album and the collection, once
	if stats and not backfilled then
		local album = if type(data.album) == "table" then data.album else {}
		local rarityFloor: { [string]: number } = {}
		local variantFloor: { [string]: number } = {}
		for spId, entry in album do
			local sp = if type(spId) == "string" then Pets.byId[spId] else nil
			if sp and type(entry) == "table" and entry.d == true then
				rarityFloor[sp.rarity] = (rarityFloor[sp.rarity] or 0) + 1
				if type(entry.v) == "table" then
					for key, on in entry.v do
						if on == true and type(key) == "string" and VARIANTS[key] and key ~= "normal" then
							variantFloor[key] = (variantFloor[key] or 0) + 1
						end
					end
				end
			end
		end
		local function raise(mapName: string, floors: { [string]: number })
			for key, floor in floors do
				local m = stats[mapName]
				if type(m) ~= "table" then
					m = {}
					stats[mapName] = m
				end
				if count(m[key]) < floor then
					m[key] = floor
					table.insert(repaired, `stats.{mapName}[{key}] from the album`)
				end
			end
		end
		raise("byRarity", rarityFloor)
		raise("byVariant", variantFloor)
		local fives = 0
		if type(data.pets) == "table" then
			for _, rec in data.pets do
				if type(rec) == "table" and type(rec.stars) == "number" and rec.stars >= 5 then
					fives += 1
				end
			end
		end
		if count(stats.star5) < fives then
			stats.star5 = fives
			table.insert(repaired, "stats.star5 from the collection")
		end
	end
	-- titles
	if type(data.titles) ~= "table" then
		data.titles = { owned = {}, equipped = "" }
		table.insert(repaired, "titles")
	end
	local t = data.titles
	if type(t.owned) ~= "table" then
		t.owned = {}
		table.insert(repaired, "titles.owned")
	end
	for k, v in t.owned do
		if type(k) ~= "string" or not v then
			t.owned[k] = nil
			table.insert(repaired, `titles.owned[{tostring(k)}]`)
		elseif v ~= true then
			t.owned[k] = true
			table.insert(repaired, `titles.owned[{k}]`)
		end
	end
	local eq = t.equipped
	local valid = type(eq) == "string" and (eq == "" or (Titles.byId[eq] ~= nil and t.owned[eq] == true))
	if not valid then
		t.equipped = ""
		table.insert(repaired, "titles.equipped")
	end
	t.backfilled = true -- not a repair: every profile's first load after TTL-01 sets it
	return repaired
end

-- One card of the Titles tab.
export type Card = {
	title: Titles.Title,
	earned: boolean, -- owned (the server granted it)
	equipped: boolean,
	have: number,
	need: number,
}

-- The Titles tab for a profile: owned titles first, then unearned ones that are live and not
-- secret, each group in catalogue order. Returns (cards, how many of them are earned).
function TitleLogic.view(profile: any): ({ Card }, number)
	local owned = TitleLogic.ownedSet(profile)
	local equipped = TitleLogic.equipped(profile)
	local earnedCards, rest = {}, {}
	for _, t in Titles.list do
		local have, need = TitleLogic.progress(profile, t)
		if owned[t.id] == true then
			table.insert(
				earnedCards,
				{ title = t, earned = true, equipped = equipped == t, have = math.max(have, need), need = need }
			)
		elseif not t.secret and Titles.isLive(t) then
			table.insert(
				rest,
				{ title = t, earned = false, equipped = false, have = math.min(have, need), need = need }
			)
		end
	end
	local n = #earnedCards
	for _, c in rest do
		table.insert(earnedCards, c)
	end
	return earnedCards, n
end

-- Rich text escape for text placed inside a rich text string (chat prefix).
function TitleLogic.escape(text: string): string
	local out = string.gsub(text, "&", "&amp;")
	out = string.gsub(out, "<", "&lt;")
	out = string.gsub(out, ">", "&gt;")
	out = string.gsub(out, '"', "&quot;")
	out = string.gsub(out, "'", "&apos;")
	return out
end

function TitleLogic.color(title: Titles.Title): Color3
	return title.color or Rarities.get(title.rarity).color
end

function TitleLogic.hex(c: Color3): string
	local function byte(v: number): number
		return math.clamp(math.round(v * 255), 0, 255)
	end
	return string.format("#%02X%02X%02X", byte(c.R), byte(c.G), byte(c.B))
end

-- The chat prefix for a speaker wearing `id`: "[Title] " in the title's rarity colour before the
-- engine's own prefix (the speaker's name). nil when `id` is not a catalogue title.
function TitleLogic.chatPrefix(id: any, prefix: string): string?
	local t = if type(id) == "string" then Titles.byId[id] else nil
	if not t then
		return nil
	end
	local tag = string.format(UiText.titles.tag, TitleLogic.escape(t.name))
	return `<font color="{TitleLogic.hex(TitleLogic.color(t))}">{tag}</font> {prefix}`
end

return TitleLogic
