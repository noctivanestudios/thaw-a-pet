--!strict
-- TTL-01: Titles, earn, equip and show (GAME_SPEC R23, §4 Titles, §5, §8, §12; spec rev 46).
-- Unit (pure Shared modules plus Data/Migrate; offline in Lune:
-- `lune run tools/sim/run_specs.luau Titles.spec`):
--   catalogue: about 45 titles, Common..Legendary, every rule kind measured, ids <= 40, short plain
--     names and how-to lines (no middle dot, no bullet), secrets and systems that are not built yet;
--   AC1 every catalogue title with a fixture profile one step below its threshold (not earned) and at
--     it (earned, progress need / need); "or rarer" rarity rules and the zone albums close to the
--     line; release, a sanitize pass and the title repair never remove an owned title, and the repair
--     only raises counters;
--   the catch counters, TitleEquip's ownership check, the tab's view (earned first, names only on
--     earned cards, secret and not-built titles absent until earned), the chat prefix (rarity colour,
--     rich text escaped);
--   layout: the Titles cards and the Pets | Style tabs (rev 111) on the 13 HUD device frames (as PetsPanel.spec):
--     48 px buttons, 12 px gaps, text at least 18 px, nothing overlaps, every word and state fits, a
--     card is never taller than the body.
-- Engine (Play with a player; skipped otherwise; run with ServerStorage.QA:Invoke("runTests")):
--   AC2 a fresh player's first catch grants First Thaw once (TitleUnlocked once, one announcement),
--     a second catch and the rejoin load step grant and announce nothing; the catch counters count;
--   AC3 TitleEquip through the remote's own pipeline (Guard.dispatch): an owned id equips and sets the
--     Title attribute; an unowned id, a 41-character string, a number, an extra argument and 10 calls
--     in one second are each rejected with a logged reason and the equipped title stays.

local QaTarget = require(script.Parent.QaTarget) :: any
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Titles = require(Shared.Config.Titles) :: any
local TitleLogic = require(Shared.Logic.TitleLogic) :: any
local TitlesLayout = require(Shared.Logic.TitlesLayout) :: any
local HudLayout = require(Shared.Logic.HudLayout) :: any
local Biomes = require(Shared.Config.Biomes) :: any
local PetsConfig = require(Shared.Config.Pets) :: any
local Rarities = require(Shared.Config.Rarities) :: any
local UiText = require(Shared.Config.UiText) :: any
local Format = require(Shared.Format) :: any

local DataFolder = ServerScriptService:WaitForChild("Server"):WaitForChild("Data")
local Migrate = require(DataFolder:WaitForChild("Migrate")) :: any
local Template = require(DataFolder:WaitForChild("Template")) :: any

local EPS = 1e-6
local NAN = 0 / 0
local TEXT_FLOOR = 18 -- Theme.size.textMin (Theme needs Font, which the offline runner lacks)

-- HUD device frames (as tests/PetsPanel.spec).
local DEVICES: { any } = {
	{ name = "320 px safe width (small portrait phone)", w = 320, h = 548, touch = true },
	{ name = "667x375 phone", w = 666, h = 316, touch = true },
	{ name = "Galaxy A06 800x360", w = 705, h = 280, touch = true },
	{ name = "Galaxy A16", w = 685, h = 280, touch = true },
	{ name = "iPhone 17 Pro", w = 750, h = 323, touch = true },
	{ name = "iPhone 16 Pro Max", w = 832, h = 361, touch = true },
	{ name = "Fire HD 10", w = 959, h = 541, touch = true },
	{ name = "iPad 10th gen", w = 1179, h = 761, touch = true },
	{ name = "Average Windows", w = 1365, h = 710, touch = false },
	{ name = "HD 1080", w = 1919, h = 1021, touch = false },
	{ name = "Console 1080 (Large)", w = 1919, h = 1021, touch = false, large = true },
	{ name = "portrait phone 390x750", w = 390, h = 750, touch = true },
	{ name = "narrow desktop window 560x800", w = 560, h = 800, touch = false },
}

local function service(name: string): any
	local ok, s = pcall(function()
		return game:GetService(name)
	end)
	return if ok then s else nil
end

local function livePlayer(t: any): any
	local RunService = service("RunService")
	local p = QaTarget.player()
	if not (RunService and RunService:IsRunning() and p) then
		t.skip("needs Play with a player")
	end
	return p
end

local function checker(t: any, tag: string): (string, boolean) -> ()
	return function(what: string, ok: boolean)
		t.expect(`{tag} {what}:{ok}`).toBe(`{tag} {what}:true`)
	end
end

-- The panel card and its body in logical px (HudController: body inset 16 / 64 / 16 / 16).
local function cardOf(dev: any): (number, number)
	local scale = HudLayout.scaleFor(dev.w, dev.h, dev.touch, dev.large == true)
	local l = HudLayout.compute({ w = dev.w, h = dev.h, scale = scale, touch = dev.touch })
	return HudLayout.card(l)
end

local function bodyOf(dev: any): (number, number)
	local cw, ch = cardOf(dev)
	return cw - 32, ch - 80
end

-- A conservative stand-in for TextService:GetTextSize: 0.5 em a character (the real fonts measure
-- 0.38-0.44 em, PetsPanel.spec), lines as tall as the text size, greedy word wrap.
local function measure(text: string, width: number, size: number, _display: boolean): (number, number)
	local cw = 0.5 * size
	local lines, widest, x = 1, 0, 0
	for _, word in string.split(text, " ") do
		local ww = (utf8.len(word) or #word) * cw
		if x > 0 and x + cw + ww > width then
			lines += 1
			widest = math.max(widest, x)
			x = ww
		else
			x += (if x > 0 then cw else 0) + ww
		end
	end
	return math.max(widest, x), lines * size
end

local function inside(r: any, w: number, h: number): boolean
	return r.x >= -EPS and r.y >= -EPS and r.x + r.w <= w + EPS and r.y + r.h <= h + EPS and r.w >= 0 and r.h >= 0
end

local function apart(a: any, b: any): boolean
	return not HudLayout.overlaps(a, b)
end

local function near(a: number, b: number): boolean
	return math.abs(a - b) < EPS
end

-- The glyph rule of tests/Ui.spec: plain ASCII (no middle dot, no bullet).
local function plain(s: string): boolean
	for _, code in utf8.codes(s) do
		if code > 126 or code == 0xB7 or code == 0x2022 then
			return false
		end
	end
	return true
end

local function rarityOfTier(tier: number): string
	for _, r in Rarities.list do
		if r.tier == tier then
			return r.id
		end
	end
	error(`no rarity of tier {tier}`)
end

local function speciesOf(rarity: string): string
	for _, sp in PetsConfig.list do
		if sp.rarity == rarity then
			return sp.id
		end
	end
	error(`no {rarity} species`)
end

-- A fixture profile whose measured quantity for `rule` is exactly `n` (TTL-01-AC1). For the zone
-- albums, n - 1 complete zones also get all but one species of the next zone (the closest miss).
local function fixture(rule: any, n: number): any
	local p: any = {
		stats = {
			freed = 0,
			fused = 0,
			star5 = 0,
			trades = 0,
			coresJoined = 0,
			comets = 0,
			helped = 0,
			byRarity = {},
			byVariant = {},
			weatherFreed = {},
			byGrade = {},
		},
		album = {},
		zones = {},
		heater = 1,
		pets = {},
		titles = { owned = {}, equipped = "" },
	}
	local k = rule.kind
	if k == "freed" then
		p.stats.freed = n
	elseif k == "rarity" then
		p.stats.byRarity[rarityOfTier(rule.from)] = n
		p.stats.byRarity[rarityOfTier(rule.from - 1)] = 50 -- rarer only: the tier below never counts
	elseif k == "variant" then
		p.stats.byVariant[rule.key] = n
		p.stats.byVariant.normal = 99
	elseif k == "zones" then
		for i = 1, n do
			p.zones[Biomes.list[i].id] = true
		end
		p.zones.nowhere = true -- not a zone: never counted
	elseif k == "species" then
		for i = 1, n do
			p.album[PetsConfig.NUMBERED[i]] = { d = true, v = {} }
		end
		p.album.not_a_species = { d = true, v = {} }
	elseif k == "biomes" then
		for i, b in Biomes.list do
			local all = PetsConfig.byBiome[b.id]
			local take = if i <= n then #all elseif i == n + 1 then #all - 1 else 0
			for j = 1, take do
				p.album[all[j].id] = { d = true, v = {} }
			end
		end
	elseif k == "evolutions" then
		p.stats.fused = n
	elseif k == "star5" then
		p.stats.star5 = n
	elseif k == "heater" then
		p.heater = n
	elseif k == "trades" then
		p.stats.trades = n
	elseif k == "cores" then
		p.stats.coresJoined = n
	elseif k == "comets" then
		p.stats.comets = n
	elseif k == "helped" then
		p.stats.helped = n
	elseif k == "weather" then
		p.stats.weatherFreed[rule.key] = n
		p.stats.weatherFreed.clear = 99
	elseif k == "gradeCatches" then
		p.stats.byGrade[tostring(rule.from)] = n
		p.stats.byGrade[tostring(rule.from - 1)] = 99
	elseif k == "fairyCatches" then
		p.stats.fairyCatches = n
	elseif k == "speciesBest" then
		for i = 1, n do
			p.album[PetsConfig.NUMBERED[i]] = { d = true, v = {}, b = rule.from }
		end
		p.album[PetsConfig.NUMBERED[n + 1]] = { d = true, v = {}, b = rule.from - 1 }
	elseif k == "secrets" then
		-- rev 111 (ACH-01): secrets found are the "sec." ids done; other done ids never count
		p.achievements = { done = { ["birch.catch5"] = 1, ["gen.gallery"] = 1 }, counts = {}, steps = {} }
		for i = 1, n do
			p.achievements.done[`sec.fixture{i}`] = 1
		end
	elseif k == "secret" then
		-- rev 111 (ACH-01): the one secret `key` found; another secret never counts
		p.achievements = { done = { ["sec.other"] = 1 }, counts = {}, steps = {} }
		if n >= 1 then
			p.achievements.done[rule.key] = 1
		end
	else
		error(`no fixture for rule kind {k}`)
	end
	return p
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

local function ownedList(profile: any): string
	local ids = {}
	for id, on in profile.titles.owned do
		if on == true then
			table.insert(ids, tostring(id))
		end
	end
	table.sort(ids)
	return table.concat(ids, ",")
end

return function(t: any)
	t.test("TTL-01 catalogue: about 45 titles, Common..Legendary, short plain texts, ids <= 40", function()
		local check = checker(t, "catalogue")
		-- 46 of rev 46, 4 secret titles (rev 111) and Starstruck (rev 110)
		check("53 titles", #Titles.list == 53)
		local rarityOk: { [string]: boolean } = {}
		for _, id in Titles.RARITIES do
			rarityOk[id] = true
			check(`{id} is a Rarities id`, Rarities.byId[id] ~= nil)
		end
		local seenRarity: { [string]: boolean } = {}
		local secrets, notLive = 0, 0
		for _, title in Titles.list do
			local tag = title.id
			check(`{tag} id <= 40`, #title.id <= Titles.MAX_ID)
			check(`{tag} rarity`, rarityOk[title.rarity] == true)
			seenRarity[title.rarity] = true
			check(`{tag} rule measured`, TitleLogic.quantity(fixture(title.rule, 1), title.rule) ~= nil)
			check(`{tag} count >= 1`, title.rule.count >= 1 and title.rule.count == math.floor(title.rule.count))
			check(`{tag} name plain, <= 20`, plain(title.name) and #title.name <= 20 and #title.name > 0)
			check(`{tag} how plain, <= 40`, plain(title.how) and #title.how <= 40 and #title.how > 0)
			check(
				`{tag} name and how from UiText`,
				UiText.titleName[tag] == title.name and UiText.titleHow[tag] == title.how
			)
			secrets += if title.secret then 1 else 0
			notLive += if Titles.isLive(title) then 0 else 1
		end
		for id in rarityOk do
			check(`some title is {id}`, seenRarity[id] == true)
		end
		check("2..6 secret titles", secrets >= 2 and secrets <= 6)
		-- the titles the spec names: First Thaw (AC2), Warm Hands at 25 helped (R31), Starkeeper (id
		-- sunkeeper; rev 147: was Sunkeeper) for all 8 zone albums (R34) and the three Spark titles (QLT-02)
		check("First Thaw", Titles.byId.firstThaw.name == "First Thaw" and Titles.byId.firstThaw.rule.count == 1)
		check("Warm Hands", Titles.byId.warmHands.rule.kind == "helped" and Titles.byId.warmHands.rule.count == 25)
		check(
			"Starkeeper",
			Titles.byId.sunkeeper.name == "Starkeeper"
				and Titles.byId.sunkeeper.rule.kind == "biomes"
				and Titles.byId.sunkeeper.rule.count == #Biomes.list
		)
		check(
			"Spark titles",
			Titles.byId.brightEye ~= nil and Titles.byId.sparkScholar ~= nil and Titles.byId.pristineFinder ~= nil
		)
		-- systems that are not built yet: their titles exist and are hidden until earned. Since the
		-- 2026-12-05 build round every system is built (trade, core, comet, cothaw all LIVE), so the
		-- count is whatever Titles.LIVE leaves off (0 now), never a title without a system flag.
		local off = 0
		for _, title in Titles.list do
			off += if title.needs ~= nil and Titles.LIVE[title.needs] ~= true then 1 else 0
		end
		check("titles of systems not built yet", notLive == off)
		for _, key in { "count", "notEarned", "earned", "wearing", "wear", "takeOff", "unlocked", "unlockedMany" } do
			local s = UiText.titles[key]
			check(`UiText.titles.{key}`, type(s) == "string" and plain(s))
		end
		check(
			"UiText.panel.Style (rev 111: the Titles tab is the Style wardrobe)",
			UiText.panel.Style == "Style" and UiText.panel.Titles == nil
		)
	end)

	-- B68 D10 (the phone audit: "Epic Eye" showed in Rare's blue beside the Epic pet's purple)

	t.test("Fairy title is pink, hidden until the first chase and granted once", function()
		local title = Titles.byId.sheWasAFairy
		for _, id in { "moon_maid", "cloud_courier", "aurora_princess", "sir_briar" } do
			local p = fixture(title.rule, 0)
			p.album[id] = { d = true, b = 9, v = {} }
			TitleLogic.countCatch(p.stats, "mythic", "normal", nil)
			TitleLogic.countCatch(p.stats, "mythic", "normal", nil, PetsConfig.NUMBERED[1])
			t.expect(TitleLogic.visible(p, title)).toBe(false)
			TitleLogic.countCatch(p.stats, "mythic", "normal", nil, id)
			t.expect(TitleLogic.earned(p, title)).toBe(true)
			p.titles.owned[title.id] = true
			TitleLogic.countCatch(p.stats, "mythic", "normal", nil, id)
			t.expect(table.find(TitleLogic.newlyEarned(p), title.id)).toBe(nil)
			t.expect(TitleLogic.color(title)).toBe(Color3.fromRGB(255, 147, 204))
			t.expect(title.name).toBe("She was a fairy")
		end
	end)

	t.test("TTL-01 a title that names a pet rarity wears that rarity's colour", function()
		local check = checker(t, "rarity word")
		local named = 0
		for _, title in Titles.list do
			local name = " " .. string.lower(title.name) .. " "
			for _, r in Rarities.list do
				if string.find(name, "%W" .. string.lower(r.name) .. "%W") then
					named += 1
					check(`{title.id} ({title.name}) is {r.id}`, title.rarity == r.id)
					local c, want = TitleLogic.color(title), r.color
					check(`{title.id} colour`, c == want)
				end
			end
		end
		check("Epic Eye checked", named >= 1)
	end)

	t.test("TTL-01-AC1 every title: not earned one step below its threshold, earned at it", function()
		local check = checker(t, "AC1")
		for _, title in Titles.list do
			local need = title.rule.count
			local below = fixture(title.rule, need - 1)
			local at = fixture(title.rule, need)
			local haveBelow = TitleLogic.progress(below, title)
			local haveAt, needAt = TitleLogic.progress(at, title)
			check(`{title.id} below measures {need - 1}`, haveBelow == need - 1)
			check(`{title.id} not earned at {need - 1}`, not TitleLogic.earned(below, title))
			check(`{title.id} earned at {need}`, TitleLogic.earned(at, title))
			check(`{title.id} progress {need}/{need}`, haveAt == need and needAt == need)
			check(`{title.id} newly earned at {need}`, table.find(TitleLogic.newlyEarned(at), title.id) ~= nil)
			check(`{title.id} not newly earned below`, table.find(TitleLogic.newlyEarned(below), title.id) == nil)
			-- owned: never newly earned again
			at.titles.owned[title.id] = true
			check(`{title.id} owned is not granted twice`, table.find(TitleLogic.newlyEarned(at), title.id) == nil)
		end
		-- "or rarer": one Divine catch earns every rarity title
		local divine: any = { stats = { byRarity = { divine = 1 } } }
		for _, title in Titles.list do
			if title.rule.kind == "rarity" then
				check(`{title.id} by a Divine catch`, TitleLogic.earned(divine, title))
			end
		end
		-- garbage counters count nothing and never throw
		local junk: any = {
			stats = { freed = NAN, fused = -3, star5 = 1.5, byRarity = { epic = "4" }, weatherFreed = 7 },
			zones = "all",
			album = 12,
			heater = math.huge,
		}
		check("junk earns nothing", #TitleLogic.earnedIds(junk) == 0 and #TitleLogic.earnedIds({}) == 0)
		check("unknown rule kind never met", not TitleLogic.earned({}, { rule = { kind = "nope", count = 0 } }))
	end)

	t.test("TTL-01-AC1 release, sanitize and the title repair never remove an owned title", function()
		local check = checker(t, "never removed")
		-- a player with progress who owns what it earned, plus a title a later catalogue may drop
		local data = deepCopy(Template)
		data.stats.freed = 120
		data.stats.byRarity = { rare = 2 }
		data.heater = 4
		data.zones[Biomes.list[2].id] = true
		local epic = speciesOf("epic")
		data.album[epic] = { d = true, v = { normal = true, golden = true } }
		data.pets.a =
			{ id = "a", sp = epic, sz = 1, va = "golden", stars = 5, lk = false, bd = false, src = "thaw", at = 1 }
		for _, id in TitleLogic.newlyEarned(data) do
			data.titles.owned[id] = true
		end
		data.titles.owned.retiredTitle = true
		data.titles.equipped = "iceBreaker"
		check("fixture owns iceBreaker", data.titles.owned.iceBreaker == true)
		local before = ownedList(data)
		-- release (or trade) every pet: nothing owned goes, nothing earned by counters stops being earned
		data.pets = {}
		data.exhibit = {}
		check("release keeps owned", ownedList(data) == before)
		for id in data.titles.owned do
			local title = Titles.byId[id]
			if title then
				check(`{id} still earned after release`, TitleLogic.earned(data, title))
			end
		end
		-- a sanitize pass (load repair) keeps every owned title and the equipped one
		local repaired = Migrate.sanitize(data)
		check("sanitize keeps owned", ownedList(data) == before)
		check("sanitize keeps the equipped title", data.titles.equipped == "iceBreaker")
		check("returns a list", type(repaired) == "table")
		-- lower bounds only raise: the album's Epic and Golden, the 5-star pet (gone now: no raise)
		check("byRarity.epic raised to 1", data.stats.byRarity.epic == 1)
		check("byRarity.rare kept", data.stats.byRarity.rare == 2)
		check("byVariant.golden raised to 1", data.stats.byVariant.golden == 1)
		check("freed kept", data.stats.freed == 120)
		-- the lower bounds run once: a pet found later (bought, traded) never fills a counter on load
		check("backfill marked", data.titles.backfilled == true)
		local legendary = speciesOf("legendary")
		data.album[legendary] = { d = true, v = { normal = true, crystal = true } }
		data.pets.b = {
			id = "b",
			sp = legendary,
			sz = 1,
			va = "crystal",
			stars = 5,
			lk = false,
			bd = true,
			src = "trade",
			at = 2,
		}
		Migrate.sanitize(data)
		check("backfill once: byRarity", (data.stats.byRarity.legendary or 0) == 0)
		check("backfill once: byVariant", (data.stats.byVariant.crystal or 0) == 0)
		check("backfill once: star5", data.stats.star5 == 0)
		check("still owned after a second sanitize", ownedList(data) == before)
		-- broken values: odd owned values are kept as owned, junk keys and false go, a broken
		-- equipped id is cleared; a missing titles table is rebuilt
		local odd = deepCopy(Template)
		odd.titles = { owned = { firstThaw = true, sunkeeper = 1, gone = false, [5] = true }, equipped = "explorer" }
		odd.stats.freed = NAN
		odd.stats.star5 = -2
		odd.stats.weatherFreed = { blizzard = 3, aurora = NAN, [7] = 1 }
		TitleLogic.repairProfile(odd)
		check("truthy owned kept as true", odd.titles.owned.sunkeeper == true and odd.titles.owned.firstThaw == true)
		check("false and number keys dropped", odd.titles.owned.gone == nil and odd.titles.owned[5] == nil)
		check("equipped not owned cleared", odd.titles.equipped == "")
		check("broken counters repaired", odd.stats.freed == 0 and odd.stats.star5 == 0)
		check(
			"broken map entries dropped",
			odd.stats.weatherFreed.blizzard == 3 and odd.stats.weatherFreed.aurora == nil
		)
		local again = ownedList(odd)
		TitleLogic.repairProfile(odd)
		check("repair is stable", ownedList(odd) == again)
		local none = deepCopy(Template)
		none.titles = nil
		TitleLogic.repairProfile(none)
		check(
			"titles rebuilt",
			type(none.titles) == "table" and none.titles.equipped == "" and next(none.titles.owned) == nil
		)
		-- an owned title the catalogue no longer lists is kept but cannot stay equipped
		local retired = deepCopy(Template)
		retired.titles = { owned = { retiredTitle = true }, equipped = "retiredTitle" }
		Migrate.sanitize(retired)
		check("retired kept", retired.titles.owned.retiredTitle == true and retired.titles.equipped == "")
		-- the template carries the §5 title fields (Reconcile fills them for older saves)
		check("template titles", type(Template.titles) == "table" and Template.titles.equipped == "")
		for _, key in { "comets", "helped", "star5" } do
			check(`template stats.{key}`, Template.stats[key] == 0)
		end
		for _, key in { "byRarity", "byVariant", "weatherFreed" } do
			check(`template stats.{key}`, type(Template.stats[key]) == "table")
		end
	end)

	t.test("TTL-01 catch counters, TitleEquip ownership, the tab view and the chat prefix", function()
		local check = checker(t, "rules")
		-- countCatch: rarity, variant and weather; unknown keys are not counted
		local stats: any = {}
		TitleLogic.countCatch(stats, "epic", "golden", "blizzard")
		TitleLogic.countCatch(stats, "epic", "normal", nil)
		TitleLogic.countCatch(stats, "nope", "plaid", "volcano")
		check("byRarity", stats.byRarity.epic == 2 and stats.byRarity.nope == nil)
		check("byVariant", stats.byVariant.golden == 1 and stats.byVariant.normal == 1 and stats.byVariant.plaid == nil)
		check("weatherFreed", stats.weatherFreed.blizzard == 1 and stats.weatherFreed.volcano == nil)
		TitleLogic.countCatch(nil, "epic", "golden", "blizzard") -- no stats: no error
		-- canEquip
		local p: any = { titles = { owned = { firstThaw = true, retiredTitle = true }, equipped = "" } }
		local function reason(id: any): string
			local ok, why = TitleLogic.canEquip(p, id)
			return if ok then "ok" else tostring(why)
		end
		check("owned", reason("firstThaw") == "ok")
		check("clear", reason("") == "ok")
		check("unowned", reason("sunkeeper") == "not earned")
		check("unknown", reason("retiredTitle") == "unknown title" and reason("madeUp") == "unknown title")
		check("41 chars", reason(string.rep("a", 41)) == "args")
		check("number", reason(5) == "args" and reason(nil) == "args")
		-- view: owned first (catalogue order), then live unearned ones without secrets
		local v: any = fixture({ kind = "freed" }, 30)
		v.titles.owned = { thawApprentice = true, firstThaw = true, pristineFinder = true }
		v.titles.equipped = "thawApprentice"
		local cards, earnedCount = TitleLogic.view(v)
		check("earned count", earnedCount == 3)
		check(
			"earned first in catalogue order",
			cards[1].title.id == "firstThaw" and cards[2].title.id == "thawApprentice"
		)
		check("owned secret shown", cards[3].title.id == "pristineFinder" and cards[3].earned)
		check("equipped flag", cards[2].equipped and not cards[1].equipped)
		local seen: { [string]: boolean } = {}
		for i, c in cards do
			seen[c.title.id] = true
			if i > earnedCount then
				check(`{c.title.id} unearned`, not c.earned and not c.equipped)
				check(`{c.title.id} not secret`, not c.title.secret)
				check(`{c.title.id} live`, Titles.isLive(c.title))
				check(`{c.title.id} progress <= need`, c.have <= c.need)
			end
		end
		check("unearned secret absent", seen.beyondTheIce == nil and seen.nightLight == nil)
		-- a title of a system that is not built yet stays out of the tab (comets until SOC-02 sets LIVE.comet)
		check("not-built system absent", seen.stargazer == (if Titles.LIVE.comet then true else nil))
		check("Core Ice and co-thaw titles live (COR-01, ZON-07)", seen.coreBreaker == true and seen.warmHands == true)
		check("trade titles live (TRD-01)", seen.fairTrader == true)
		check("unearned shown", seen.iceBreaker == true)
		local iceBreaker
		for _, c in cards do
			if c.title.id == "iceBreaker" then
				iceBreaker = c
			end
		end
		check("progress 30/100", iceBreaker ~= nil and iceBreaker.have == 30 and iceBreaker.need == 100)
		-- an equipped id that is not owned is not equipped
		v.titles.equipped = "sunkeeper"
		check("equipped needs ownership", TitleLogic.equipped(v) == nil)
		-- chat prefix: the rarity colour, the tag, the engine's prefix after it, rich text escaped
		local prefix = TitleLogic.chatPrefix("iceBreaker", "Ana:")
		local hex = TitleLogic.hex(Rarities.byId[Titles.byId.iceBreaker.rarity].color)
		check("prefix", prefix == `<font color="{hex}">[Ice Breaker]</font> Ana:`)
		check("hex form", string.match(hex, "^#%x%x%x%x%x%x$") ~= nil)
		check(
			"no prefix without a title",
			TitleLogic.chatPrefix(nil, "Ana:") == nil and TitleLogic.chatPrefix("madeUp", "Ana:") == nil
		)
		check(
			"escape",
			TitleLogic.escape([[<b>"Tom" & 'Jo'</b>]]) == "&lt;b&gt;&quot;Tom&quot; &amp; &apos;Jo&apos;&lt;/b&gt;"
		)
		-- every name in a prefix stays plain text inside the font tag
		for _, title in Titles.list do
			local s = TitleLogic.chatPrefix(title.id, "X:") :: string
			local inner = string.match(s, '^<font color="#%x+">(.*)</font> X:$')
			check(`{title.id} prefix shape`, inner ~= nil and string.find(inner :: string, "[<>]") == nil)
		end
	end)

	t.test("TTL-01-AC4 layout: Titles cards and the Pets | Style tabs on every HUD frame (rev 111)", function()
		local check = checker(t, "layout")
		local G, B = TitlesLayout.GAP, TitlesLayout.BUTTON
		check("gap 12", G == 12)
		check("button 48", B == 48)
		check(
			"text floors",
			TitlesLayout.TEXT >= TEXT_FLOOR
				and TitlesLayout.NAME_TEXT >= TEXT_FLOOR
				and TitlesLayout.TAB_TEXT >= TEXT_FLOOR
		)
		local ref = TitlesLayout.reference()
		local actions = { UiText.titles.wear, UiText.titles.takeOff }
		for _, dev in DEVICES do
			local tag = dev.name
			local w, h = bodyOf(dev)
			local g = TitlesLayout.grid(w, h, measure)
			-- the grid fits the body width and leaves the scroll bar its gap
			check(`{tag} grid within the body`, g.gridW <= w - G + EPS and g.cols >= 1)
			check(`{tag} card at least the minimum`, g.cardW >= TitlesLayout.CARD_MIN - EPS or g.cols == 1)
			check(`{tag} card fits the body height`, g.cardH <= h + EPS)
			check(`{tag} count line`, inside(g.count, w, h) and near(g.count.h, TitlesLayout.COUNT_H))
			-- 3 rows of cards: one gap apart across and down, never overlapping
			local n = g.cols * 3
			for i = 1, n do
				local r = TitlesLayout.card(g, i)
				check(`{tag} card {i} under the count`, r.y >= g.count.y + g.count.h + G - EPS)
				check(`{tag} card {i} inside`, r.x >= -EPS and r.x + r.w <= w - G + EPS)
				if i > 1 and (i - 1) % g.cols ~= 0 then
					local prev = TitlesLayout.card(g, i - 1)
					check(`{tag} card {i - 1}/{i} one gap`, near(r.x - (prev.x + prev.w), G) and near(r.y, prev.y))
				end
				if i > g.cols then
					local above = TitlesLayout.card(g, i - g.cols)
					check(`{tag} card {i} one gap under`, near(r.y - (above.y + above.h), G))
				end
			end
			check(`{tag} height`, near(TitlesLayout.height(g, n), TitlesLayout.card(g, n).y + g.cardH))
			-- inside a card: name, how-to line, bottom row; nothing overlaps; the button is 48 px
			local cw, ch = g.cardW, g.cardH
			for _, part in { "name", "how", "status", "statusWide", "action" } do
				check(`{tag} {part} inside the card`, inside((g :: any)[part], cw, ch))
			end
			check(`{tag} name/how apart`, apart(g.name, g.how))
			check(`{tag} how/row apart`, apart(g.how, g.statusWide) and apart(g.how, g.action))
			check(`{tag} status/action one gap`, g.status.x + g.status.w + G <= g.action.x + EPS)
			check(`{tag} action 48`, near(g.action.h, B) and g.action.w >= B)
			check(
				`{tag} padding`,
				g.name.x >= TitlesLayout.PAD - EPS and g.action.x + g.action.w <= cw - TitlesLayout.PAD + EPS
			)
			-- every text fits its block: wrapped height, no word wider than the block
			for _, s in ref.names do
				local tw, th = measure(s, g.name.w - TitlesLayout.WRAP_SLACK, TitlesLayout.NAME_TEXT, true)
				check(`{tag} name "{s}" fits`, th <= g.name.h + EPS and tw <= g.name.w + EPS)
			end
			for _, s in ref.hows do
				local tw, th = measure(s, g.how.w - TitlesLayout.WRAP_SLACK, TitlesLayout.TEXT, false)
				check(`{tag} how "{s}" fits`, th <= g.how.h + EPS and tw <= g.how.w + EPS)
			end
			for _, s in { UiText.titles.earned, UiText.titles.wearing } do
				local tw = measure(s, math.huge, TitlesLayout.TEXT, false)
				check(`{tag} state "{s}" one line`, tw <= g.status.w + EPS)
			end
			for _, s in ref.states do
				local tw = measure(s, math.huge, TitlesLayout.TEXT, false)
				check(`{tag} progress "{s}" one line`, tw <= g.statusWide.w + EPS)
			end
			for _, s in actions do
				local tw = measure(s, math.huge, TitlesLayout.TEXT, false)
				check(`{tag} action "{s}" fits`, tw + 2 * 8 <= g.action.w + EPS)
			end
			-- tabs in the card header: inside the card, clear of Close by a gap, equal, one gap apart
			local cardW = cardOf(dev)
			local tabs = TitlesLayout.tabs(cardW, 2)
			local close = {
				x = cardW - TitlesLayout.CLOSE_INSET - TitlesLayout.CLOSE,
				y = TitlesLayout.CLOSE_INSET,
				w = TitlesLayout.CLOSE,
				h = TitlesLayout.CLOSE,
			}
			for i, r in tabs do
				check(`{tag} tab {i} 48 tall`, near(r.h, B))
				check(`{tag} tab {i} from the body edge`, r.x >= TitlesLayout.CARD_INSET - EPS)
				check(`{tag} tab {i} clear of Close`, HudLayout.distance(r, close) >= G - EPS)
				check(`{tag} tab {i} above the body`, r.y + r.h <= 64 + EPS)
				local label = UiText.panel[if i == 1 then "Collection" else "Style"]
				local tw = measure(label, math.huge, TitlesLayout.TAB_TEXT, true)
				check(`{tag} tab "{label}" fits`, tw + 2 * TitlesLayout.TAB_PAD <= r.w + EPS)
			end
			check(`{tag} tabs one gap`, near(tabs[2].x - (tabs[1].x + tabs[1].w), G) and near(tabs[1].w, tabs[2].w))
		end
		-- the progress text uses the Coins separators ("2,500 / 2,500")
		check(
			"progress format",
			string.format(UiText.titles.progress, Format.coins(2500), Format.coins(2500)) == "2,500 / 2,500"
		)
	end)

	-- G2 judge 2026-12-10 (image 13): the "Earned" label on every row and the how-to line were clutter in a
	-- list of earned titles (owner rule: minimal player text). The wardrobe card is the name, Wear / Take off
	-- and, on the worn one only, "Wearing".
	t.test("TTL-01-AC4 wardrobe card: name and Wear / Take off, no how-to line, on every HUD frame", function()
		local check = checker(t, "wardrobe")
		local G, B = TitlesLayout.GAP, TitlesLayout.BUTTON
		local ref = TitlesLayout.reference()
		for _, dev in DEVICES do
			local tag = dev.name
			local w, h = bodyOf(dev)
			local full = TitlesLayout.grid(w, h, measure)
			local g = TitlesLayout.grid(w, h, measure, true)
			check(`{tag} no how block`, g.how.h == 0)
			check(`{tag} shorter than the tab card`, g.cardH < full.cardH)
			check(`{tag} same columns`, g.cols == full.cols and near(g.cardW, full.cardW))
			check(`{tag} card fits the body height`, g.cardH <= h + EPS)
			local cw, ch = g.cardW, g.cardH
			for _, part in { "name", "status", "action" } do
				check(`{tag} {part} inside the card`, inside((g :: any)[part], cw, ch))
			end
			check(`{tag} name/row apart`, apart(g.name, g.action) and apart(g.name, g.status))
			check(`{tag} status/action one gap`, g.status.x + g.status.w + G <= g.action.x + EPS)
			check(`{tag} action 48`, near(g.action.h, B) and g.action.w >= B)
			for _, s in ref.names do
				local tw, th = measure(s, g.name.w - TitlesLayout.WRAP_SLACK, TitlesLayout.NAME_TEXT, true)
				check(`{tag} name "{s}" fits`, th <= g.name.h + EPS and tw <= g.name.w + EPS)
			end
			local tw = measure(UiText.titles.wearing, math.huge, TitlesLayout.TEXT, false)
			check(`{tag} "Wearing" one line`, tw <= g.status.w + EPS)
			for _, s in { UiText.titles.wear, UiText.titles.takeOff } do
				local aw = measure(s, math.huge, TitlesLayout.TEXT, false)
				check(`{tag} action "{s}" fits`, aw + 2 * 8 <= g.action.w + EPS)
			end
		end
	end)

	-- Engine -----------------------------------------------------------------------------------------

	t.test("TTL-01 engine: title prefixes have a modern chat channel in the built place", function()
		livePlayer(t)
		local chat = game:GetService("TextChatService")
		local channels = chat:FindFirstChild("TextChannels")
		local general = channels and channels:FindFirstChild("RBXGeneral")
		t.expect(general ~= nil and general:IsA("TextChannel")).toBe(true)
		t.expect(ServerScriptService:FindFirstChild("ChatServiceRunner") == nil).toBe(true)
		t.expect(ReplicatedStorage:FindFirstChild("DefaultChatSystemChatEvents") == nil).toBe(true)
	end)

	t.test("TTL-01-AC2 engine: First Thaw once, one TitleUnlocked, one toast, not again after a rejoin", function()
		local p = livePlayer(t)
		local Server = ServerScriptService.Server
		local Rewards = require(Server.Systems.Rewards) :: any
		local Pets = require(Server.Systems.Pets) :: any
		local Sync = require(Server.Systems.Sync) :: any
		local Exhibit = require(Server.Systems.Exhibit) :: any
		local Wallet = require(Server.Systems.Wallet) :: any
		local TitleSystem = require(Server.Systems.Titles) :: any
		local PlayerData = require(Server.Data.PlayerData) :: any
		local Analytics = require(Server.Analytics) :: any
		local Workspace = service("Workspace")
		local profile = PlayerData.get(p)
		t.expect(profile ~= nil).toBe(true)
		PlayerData.markQA(p)
		local saved = {
			pets = PlayerData.deepCopy(profile.pets),
			exhibit = PlayerData.deepCopy(profile.exhibit),
			followers = table.clone(profile.followers),
			followSlots = profile.followSlots,
			album = PlayerData.deepCopy(profile.album),
			stats = PlayerData.deepCopy(profile.stats),
			titles = PlayerData.deepCopy(profile.titles),
			-- the catch may also change these (Album milestones, the first-pet time; the retired Ember fields)
			milestones = PlayerData.deepCopy(profile.milestones),
			embers = profile.embers,
			emberZones = PlayerData.deepCopy(profile.emberZones),
			ftue = PlayerData.deepCopy(profile.ftue),
			coins = profile.coins,
			attribute = p:GetAttribute(TitleSystem.ATTRIBUTE),
		}
		if not Pets.hasRoom(p, 5) then
			t.skip("needs room for 5 pets")
		end
		local events: { { name: string, fields: any } } = {}
		Analytics.setBackend({
			onboarding = function()
				return true
			end,
			economy = function() end,
			custom = function(_player, name, _value, fields)
				table.insert(events, { name = name, fields = fields })
			end,
		})
		local field1 = Enum.AnalyticsCustomFieldKeys.CustomField01.Name
		local function unlocked(id: string): number
			local n = 0
			for _, e in events do
				if e.name == "TitleUnlocked" and e.fields and e.fields[field1] == id then
					n += 1
				end
			end
			return n
		end
		local function announcedCount(id: string): number
			local n = 0
			for _, a in TitleSystem.announced(p) do
				n += if a == id then 1 else 0
			end
			return n
		end
		local ok, err = pcall(function()
			-- a fresh player's counters and titles (the pets and album stay: restored below)
			profile.stats = PlayerData.deepCopy(Template.stats)
			profile.titles = { owned = {}, equipped = "" }
			local before = announcedCount("firstThaw")
			local weather = Workspace:GetAttribute("Weather")
			local sp = speciesOf("common")
			local function catch()
				local prize = Rewards.create(p, { sp = sp, rarity = "common", sz = 1, va = "normal", sk = 5 }, "thaw")
				local okG = Rewards.grant(prize)
				t.expect(okG).toBe(true)
			end
			catch()
			t.expect(profile.titles.owned.firstThaw).toBe(true)
			t.expect(unlocked("firstThaw")).toBe(1)
			t.expect(announcedCount("firstThaw") - before).toBe(1)
			-- the catch counters the titles read
			t.expect(profile.stats.freed).toBe(1)
			t.expect(profile.stats.byRarity.common).toBe(1)
			t.expect(profile.stats.byVariant.normal).toBe(1)
			if type(weather) == "string" then
				t.expect(profile.stats.weatherFreed[weather]).toBe(1)
			end
			-- a second catch grants and announces nothing new for First Thaw
			catch()
			t.expect(unlocked("firstThaw")).toBe(1)
			t.expect(announcedCount("firstThaw") - before).toBe(1)
			-- the rejoin load step (PlayerData.onLoaded runs Titles.load): still owned, quiet
			local granted = TitleSystem.load(p)
			t.expect(table.find(granted, "firstThaw")).toBe(nil)
			t.expect(profile.titles.owned.firstThaw).toBe(true)
			t.expect(unlocked("firstThaw")).toBe(1)
			t.expect(announcedCount("firstThaw") - before).toBe(1)

			local id = "sheWasAFairy"
			local prior = announcedCount(id)
			local function fairy()
				local prize =
					Rewards.create(p, { sp = "moon_maid", rarity = "celestial", sz = 1, va = "normal", sk = 5 }, "thaw")
				prize.mode = "catch"
				prize.biome = "grotto"
				return prize
			end
			local missed = fairy()
			Rewards.discard(missed, "missed")
			t.expect((Rewards.grant(missed))).toBe(false)
			t.expect(profile.titles.owned[id] == nil).toBe(true)
			local first = fairy()
			t.expect((Rewards.grant(first))).toBe(true)
			t.expect(profile.titles.owned[id]).toBe(true)
			t.expect((Rewards.grant(first))).toBe(false)
			t.expect((Rewards.grant(fairy()))).toBe(true)
			t.expect(table.find(TitleSystem.load(p), id)).toBe(nil)
			t.expect(unlocked(id)).toBe(1)
			t.expect(announcedCount(id) - prior).toBe(1)
			t.expect(profile.stats.fairyCatches).toBe(2)
			-- the owner's state carries the titles for the tab
			local state = Sync.snapshot(p)
			t.expect(state ~= nil and state.titles.owned.firstThaw == true).toBe(true)
		end)
		Analytics.setBackend(nil)
		profile.pets = saved.pets
		profile.exhibit = saved.exhibit
		profile.followers = saved.followers
		profile.followSlots = saved.followSlots
		profile.album = saved.album
		profile.milestones = saved.milestones
		profile.embers = saved.embers
		profile.emberZones = saved.emberZones
		profile.ftue = saved.ftue
		profile.stats = saved.stats
		profile.titles = saved.titles
		p:SetAttribute(TitleSystem.ATTRIBUTE, saved.attribute)
		Wallet.setForQA(p, saved.coins)
		Sync.petsFull(p)
		Sync.markDirty(p)
		Exhibit.refresh(p)
		if not ok then
			error(err, 0)
		end
	end)

	t.test("TTL-01-AC3 engine: TitleEquip equips an owned title; every bad call is rejected and logged", function()
		local p = livePlayer(t)
		local Server = ServerScriptService.Server
		local Guard = require(Server.Net.Guard) :: any
		local RateLimit = require(Server.Net.RateLimit) :: any
		local Sync = require(Server.Systems.Sync) :: any
		local TitleSystem = require(Server.Systems.Titles) :: any
		local PlayerData = require(Server.Data.PlayerData) :: any
		local profile = PlayerData.get(p)
		t.expect(profile ~= nil).toBe(true)
		PlayerData.markQA(p)
		local saved =
			{ titles = PlayerData.deepCopy(profile.titles), attribute = p:GetAttribute(TitleSystem.ATTRIBUTE) }
		local REMOTE = TitleSystem.REMOTE
		-- the reasons of the rejections since the running total was `from` (the log keeps the last 20)
		local function newReasons(from: number): { string }
			local all = TitleSystem.rejections(p)
			local n = TitleSystem.rejectedTotal(p) - from
			t.expect(n <= #all).toBe(true)
			local out = {}
			for i = #all - n + 1, #all do
				table.insert(out, all[i])
			end
			return out
		end
		local ok, err = pcall(function()
			profile.titles.owned.firstThaw = true
			profile.titles.equipped = ""
			local unowned
			for _, title in Titles.list do
				if profile.titles.owned[title.id] ~= true then
					unowned = title.id
					break
				end
			end
			t.expect(unowned ~= nil).toBe(true)
			RateLimit.clear(p)
			local base = TitleSystem.rejectedTotal(p)
			Guard.dispatch(REMOTE, p, "firstThaw")
			t.expect(profile.titles.equipped).toBe("firstThaw")
			t.expect(p:GetAttribute(TitleSystem.ATTRIBUTE)).toBe("firstThaw")
			t.expect(#newReasons(base)).toBe(0)
			Guard.dispatch(REMOTE, p, unowned)
			Guard.dispatch(REMOTE, p, string.rep("a", 41))
			Guard.dispatch(REMOTE, p, 5)
			t.expect(table.concat(newReasons(base), ",")).toBe("not earned,args,args")
			t.expect(profile.titles.equipped).toBe("firstThaw")
			-- 10 calls in one second (the clock held still): burst 4, the other 6 refused as "rate"
			RateLimit.clear(p)
			base = TitleSystem.rejectedTotal(p)
			local now = os.clock()
			RateLimit.setClock(function()
				return now
			end)
			local okSpam, errSpam = pcall(function()
				for _ = 1, 10 do
					Guard.dispatch(REMOTE, p, unowned)
				end
			end)
			RateLimit.setClock(os.clock)
			Guard.flushDrops(p) -- the 5 drops after the first are aggregated (audit A9): report them now
			if not okSpam then
				error(errSpam, 0)
			end
			local reasons = newReasons(base)
			local rate, notEarned = 0, 0
			for _, r in reasons do
				rate += if r == "rate" then 1 else 0
				notEarned += if r == "not earned" then 1 else 0
			end
			t.expect(#reasons).toBe(10)
			t.expect(rate).toBe(6)
			t.expect(notEarned).toBe(4)
			t.expect(profile.titles.equipped).toBe("firstThaw")
			t.expect(p:GetAttribute(TitleSystem.ATTRIBUTE)).toBe("firstThaw")
			-- an extra argument is refused too; "" clears
			RateLimit.clear(p)
			base = TitleSystem.rejectedTotal(p)
			Guard.dispatch(REMOTE, p, "firstThaw", "extra")
			t.expect(table.concat(newReasons(base), ",")).toBe("args")
			Guard.dispatch(REMOTE, p, "")
			t.expect(profile.titles.equipped).toBe("")
			t.expect(p:GetAttribute(TitleSystem.ATTRIBUTE)).toBe(nil)
		end)
		RateLimit.setClock(os.clock)
		RateLimit.clear(p)
		profile.titles = saved.titles
		p:SetAttribute(TitleSystem.ATTRIBUTE, saved.attribute)
		Sync.markDirty(p)
		if not ok then
			error(err, 0)
		end
	end)
end
