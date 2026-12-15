--!strict
-- SCAR-04 (GAME_SPEC R46, R13, R21, §5; spec rev 147; rev 154: 70 %, was 75 %): the Heartwood gate.
-- AC1 (unit): Logic/HeartwoodLogic's Overworld set, target and opens() with synthetic catalogues of 120,
-- 121 and rev 148's shape (152 species, 4 with area = "inner"), independent of Config/Pets, and an
-- event-only fixture species: 84 of 120, 85 of 121, 104 of 148; and with today's catalogue, whose set
-- and target the spec works out from Config/Pets at run time (chain-zone species less inner-only and
-- event-only ones, ceil(HeartwoodLogic.PERCENT %): 104 of 148 after BST-00; spec rev 159, the Mimic Crate
-- shelved: 103 of 147; four fairies added: 106 of 151, Kilncoil: 107 of 152; rev 211's thirteen guardians
-- #157-#169 in the chain zones: 116 of 165). Traded and comet finds count (the album's found flag); an inner-only, event-only
-- or shelved species neither counts nor raises the set.
-- AC2 (unit): never re-locks (a stamped profile stays open when the set grows); sanitize keeps only known
-- area ids with whole-number values (HeartwoodLogic and Data/Migrate's load path); the load check stamps a
-- qualifying profile once, including one rev 154 lifted over the line (between 70 % and 75 %).
-- AC3 (unit): Shared/HeartwoodLayout's §5 coordinates, Logic/WorldLimits' 19 boxes, ZoneLogic.areaAt /
-- partAt / allowed / safe and the R13 presence decision (back at once, reason "part").
-- AC4, AC5 (engine, Play with a player; t.skip otherwise): the server's presence return and R21 refusal for
-- a closed player, an open player staying, and the opening on the target's discovery (once, one toast,
-- HeartwoodOpened once, the gate's Need). The seal's per-player collision and the gate count are a
-- two-client Studio check (docs/notes/RADIANT-SCAR-147.md "SCAR-04 as built").

local QaTarget = require(script.Parent.QaTarget) :: any
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Biomes = require(Shared.Config.Biomes) :: any
local PetsConfig = require(Shared.Config.Pets) :: any
local HubLayout = require(Shared.HubLayout) :: any
local Net = require(Shared.Net) :: any
local HeartwoodLayout = require(Shared.HeartwoodLayout) :: any
local HeartwoodLogic = require(Shared.Logic.HeartwoodLogic) :: any
local WorldLimits = require(Shared.Logic.WorldLimits) :: any
local ZoneLogic = require(Shared.Logic.ZoneLogic) :: any

local ROOT = 3 -- a standing character's root above the ground

local function v(x: number, y: number, z: number): Vector3
	return Vector3.new(x, y, z)
end

local function same(a: Vector3?, b: Vector3?): boolean
	return a ~= nil and b ~= nil and (a - b).Magnitude < 1e-6
end

-- Catalogue fixtures --------------------------------------------------------------------------------------

-- Synthetic catalogues, independent of Config/Pets (the live catalogue grows with every content update):
-- `n` Overworld species with fixture ids spread over the 8 chain zones (fixture_3 a night species, which
-- counts like any other), then `inner` inner-only Scar species (area = "inner"). The ids depend only on
-- the position, so a smaller fixture is the start of a bigger one, as a content update keeps the old
-- species and adds new ones.
local function fixture(n: number, inner: { string }?): any
	local list = {}
	local conditions: { [string]: any } = {}
	for i = 1, n do
		local b = Biomes.list[(i - 1) % #Biomes.list + 1]
		table.insert(list, { id = `fixture_{i}`, biome = b.id })
	end
	if n >= 3 then
		conditions.fixture_3 = { time = "night" }
	end
	local innerIds: { string } = inner or {}
	for _, id in innerIds do
		table.insert(list, { id = id, biome = "sanctum" })
		conditions[id] = { area = "inner" }
	end
	return { list = list, conditions = conditions }
end

-- Rev 148's shape (docs/notes/BESTIARY-148.md): 152 species, 4 of them inner-only, so 148 in the set.
local INNER_148 = { "fixture_inner_1", "fixture_inner_2", "fixture_inner_3", "fixture_inner_4" }

-- Today's catalogue by the rule (GAME_SPEC R46), worked out here without HeartwoodLogic: the Overworld
-- set is the species of the 8 chain zones less the event-only ones and those whose conditions carry
-- area = "inner"; `inner` lists the inner-only species. Both in catalogue order.
local function liveSets(): ({ string }, { string })
	local overworld, inner = {}, {}
	for _, sp in PetsConfig.list do
		local cond = PetsConfig.CONDITIONS[sp.id] or sp.conditions
		local area = if type(cond) == "table" then cond.area else nil
		if area == "inner" or (type(area) == "table" and table.find(area, "inner") ~= nil) then
			table.insert(inner, sp.id)
		elseif Biomes.byId[sp.biome] ~= nil and sp.eventOnly ~= true then
			table.insert(overworld, sp.id)
		end
	end
	return overworld, inner
end

-- A profile that has found the first `n` species of `ids` (album found flags), plus `extra` ids.
local function profileFound(ids: { string }, n: number, extra: { string }?): any
	local album = {}
	for i = 1, n do
		album[ids[i]] = { d = true, v = { base = true } }
	end
	if extra then
		for _, id in extra do
			album[id] = { d = true, v = { base = true } }
		end
	end
	return { album = album, areas = {}, zones = { birch = true } }
end

local function idsOf(c: any): { string }
	local set = HeartwoodLogic.set(c)
	local out = {}
	for _, sp in c.list do
		if set[sp.id] then
			table.insert(out, sp.id)
		end
	end
	return out
end

return function(t: any)
	local scar = Biomes.byId.sanctum
	local today = HeartwoodLogic.catalogue()
	local c120 = fixture(120)
	local c121 = fixture(121)
	local c148 = fixture(148, INNER_148)
	-- today: the set and target from the live catalogue at run time (104 of 148 after rev 148's BST-00),
	-- at the configured share in whole numbers (HeartwoodLogic.PERCENT; rev 154: 70)
	local liveIds, liveInner = liveSets()
	local liveNeed = math.ceil(HeartwoodLogic.PERCENT * #liveIds / 100)

	-- AC1 ---------------------------------------------------------------------------------------------------

	t.test("SCAR-04-AC1 the Overworld set and its target: 84 of 120, 85 of 121, 104 of 148", function()
		-- rev 154 (owner 2026-12-08: "Знизити до 70 %"; rev 147: 75 %)
		t.expect(HeartwoodLogic.PERCENT).toBe(70)
		t.expect(HeartwoodLogic.SHARE).toBe(0.7)
		local _, n120 = HeartwoodLogic.set(c120)
		local _, n121 = HeartwoodLogic.set(c121)
		local _, n148 = HeartwoodLogic.set(c148)
		t.expect(n120).toBe(120)
		t.expect(n121).toBe(121)
		t.expect(#c148.list).toBe(152)
		t.expect(n148).toBe(148)
		t.expect(HeartwoodLogic.target(n120)).toBe(84)
		t.expect(HeartwoodLogic.target(n121)).toBe(85)
		t.expect(HeartwoodLogic.target(n148)).toBe(104)
		-- ceil, never round, in whole numbers: a multiple of 10 needs exactly 70 % (7 of 10, never 8)
		local cases = {
			{ 1, 1 },
			{ 3, 3 },
			{ 4, 3 },
			{ 5, 4 },
			{ 8, 6 },
			{ 10, 7 },
			{ 20, 14 },
			{ 30, 21 },
			{ 122, 86 },
			{ 147, 103 },
			{ 149, 105 },
			{ 1000, 700 },
		}
		for _, case in cases do
			t.expect(`{case[1]}:{HeartwoodLogic.target(case[1])}`).toBe(`{case[1]}:{case[2]}`)
		end
		for _, bad in { 0, -5, 0 / 0, math.huge } do
			t.expect(HeartwoodLogic.target(bad)).toBe(0)
		end
		-- the inner-only species are not in rev 148's set; every chain zone's species is
		local set148 = HeartwoodLogic.set(c148)
		for _, id in INNER_148 do
			t.expect(`{id}:{set148[id] == true}`).toBe(`{id}:false`)
		end
		t.expect(set148.fixture_3).toBe(true)
		t.expect(set148.fixture_121).toBe(true)
		t.expect(set148.fixture_148).toBe(true)
		-- today: exactly the live chain-zone species less the inner-only (and event-only) ones, at ceil(70 %)
		local setToday, nToday = HeartwoodLogic.set(today)
		t.expect(nToday).toBe(#liveIds)
		local missing, leaked = {}, {}
		for _, id in liveIds do
			if not setToday[id] then
				table.insert(missing, id)
			end
		end
		for _, id in liveInner do
			if setToday[id] then
				table.insert(leaked, id)
			end
		end
		t.expect(table.concat(missing, ",")).toBe("")
		t.expect(table.concat(leaked, ",")).toBe("")
		t.expect(HeartwoodLogic.target(nToday)).toBe(liveNeed)
		-- Kilncoil joins the Overworld set without changing earlier sightings; rev 211 (9e4f8864) adds the
		-- thirteen guardians #157-#169, all in chain zones (152 -> 165, target 107 -> 116).
		t.expect(nToday).toBe(165)
		t.expect(liveNeed).toBe(116)
		t.expect(setToday.kilncoil).toBe(true)
		t.expect(setToday.mimic_crate).toBe(nil)
		t.expect(setToday.sir_briar).toBe(true)
		t.expect(setToday.moon_maid).toBe(true)
		t.expect(setToday.cloud_courier).toBe(true)
		t.expect(setToday.aurora_princess).toBe(true)
	end)

	t.test("SCAR-04-AC1 opens at the target found, not one below (today, 120 and 148)", function()
		local cases: { { any } } = { { c120, 84 }, { c121, 85 }, { c148, 104 }, { today, liveNeed } }
		for _, case in cases do
			local c: any, need: number = case[1], case[2]
			local ids = idsOf(c)
			local below = profileFound(ids, need - 1)
			local at = profileFound(ids, need)
			local p = HeartwoodLogic.progress(below, c)
			t.expect(`{p.found}/{p.need}/{p.size}`).toBe(`{need - 1}/{need}/{#ids}`)
			t.expect(HeartwoodLogic.opens(below, c)).toBe(false)
			t.expect(HeartwoodLogic.shouldStamp(below, c)).toBe(false)
			t.expect(HeartwoodLogic.opens(at, c)).toBe(true)
			t.expect(HeartwoodLogic.shouldStamp(at, c)).toBe(true)
		end
		-- the live catalogue by default, at its target worked out from the rule (liveSets)
		local ids = liveIds
		t.expect(#ids >= liveNeed + 2).toBe(true)
		t.expect(HeartwoodLogic.opens(profileFound(ids, liveNeed))).toBe(true)
		t.expect(HeartwoodLogic.opens(profileFound(ids, liveNeed - 1))).toBe(false)
		-- a seen-but-unfound entry (d = false) and garbage entries count for nothing
		local p = profileFound(ids, liveNeed - 1)
		p.album[ids[liveNeed]] = { d = false, v = {} }
		p.album[ids[liveNeed + 1]] = true
		p.album[ids[liveNeed + 2]] = { d = 1 }
		t.expect(HeartwoodLogic.progress(p).found).toBe(liveNeed - 1)
		t.expect(HeartwoodLogic.opens(p)).toBe(false)
		t.expect(HeartwoodLogic.progress({ album = "x" }).found).toBe(0)
		t.expect(HeartwoodLogic.opens(nil)).toBe(false)
	end)

	t.test("SCAR-04-AC1 traded and comet finds count; inner-only and event-only finds never do", function()
		-- found = the album's flag, whatever the source (a trade, Core Ice, a comet: Pets.discover)
		local ids = idsOf(c148)
		local traded = profileFound(ids, 103)
		traded.album[ids[104]] = { d = true, v = { base = true } } -- e.g. received in a trade
		t.expect(HeartwoodLogic.opens(traded, c148)).toBe(true)
		-- 103 Overworld finds and all 4 inner-only species (got by trade): still 103, closed
		local inner = profileFound(ids, 103, INNER_148)
		local p = HeartwoodLogic.progress(inner, c148)
		t.expect(`{p.found}/{p.need}`).toBe("103/104")
		t.expect(HeartwoodLogic.opens(inner, c148)).toBe(false)
		-- today's catalogue (the default): its inner-only species never count, even all of them found by
		-- trade; one more Overworld find (a trade too) opens it
		local live = profileFound(liveIds, liveNeed - 1, liveInner)
		local lp = HeartwoodLogic.progress(live)
		t.expect(`{lp.found}/{lp.need}/{lp.size}`).toBe(`{liveNeed - 1}/{liveNeed}/{#liveIds}`)
		t.expect(HeartwoodLogic.opens(live)).toBe(false)
		live.album[liveIds[liveNeed]] = { d = true, v = { base = true } }
		t.expect(HeartwoodLogic.opens(live)).toBe(true)
		-- rev 159: a shelved species found before it was shelved (development data) never counts either
		local shelvedFind = profileFound(liveIds, liveNeed - 1, { "mimic_crate" })
		t.expect(HeartwoodLogic.progress(shelvedFind).found).toBe(liveNeed - 1)
		t.expect(HeartwoodLogic.opens(shelvedFind)).toBe(false)
		-- an event-only species (none today): out of the set, so it neither counts nor raises the target
		local withEvent = { list = table.clone(c148.list), conditions = c148.conditions }
		table.insert(withEvent.list, { id = "fixture_event", biome = "sanctum", eventOnly = true })
		local set, n = HeartwoodLogic.set(withEvent)
		t.expect(n).toBe(148)
		t.expect(set.fixture_event).toBe(nil)
		t.expect(HeartwoodLogic.opens(profileFound(ids, 103, { "fixture_event" }), withEvent)).toBe(false)
		-- a species outside the chain zones (no such home zone) is not Overworld either
		local stray = { list = { { id = "x", biome = "inner" }, { id = "y", biome = "birch" } }, conditions = {} }
		local _, ns = HeartwoodLogic.set(stray)
		t.expect(ns).toBe(1)
		-- the area condition as a list of areas counts as inner-only too
		t.expect(HeartwoodLogic.innerOnly({ area = { "inner" } })).toBe(true)
		t.expect(HeartwoodLogic.innerOnly({ time = "night" })).toBe(false)
		t.expect(HeartwoodLogic.innerOnly(nil)).toBe(false)
	end)

	-- AC2 ---------------------------------------------------------------------------------------------------

	t.test("Kilncoil never relocks Heartwood for a player stamped at the set's target without it", function()
		local previous = { list = {}, conditions = today.conditions }
		for _, sp in today.list do
			if sp.id ~= "kilncoil" then
				table.insert(previous.list, sp)
			end
		end
		-- the target without Kilncoil (106 of 151 when it was added; 115 of 164 since rev 211's guardians)
		-- is one below today's, so the stamped player falls short of the grown set
		local _, nPrevious = HeartwoodLogic.set(previous)
		local previousNeed = HeartwoodLogic.target(nPrevious)
		t.expect(previousNeed).toBe(liveNeed - 1)
		local player = profileFound(idsOf(previous), previousNeed)
		t.expect(HeartwoodLogic.shouldStamp(player, previous)).toBe(true)
		t.expect(HeartwoodLogic.stamp(player, 1765190000)).toBe(true)
		HeartwoodLogic.sanitize(player)
		t.expect(HeartwoodLogic.progress(player).meets).toBe(false)
		t.expect(HeartwoodLogic.opens(player)).toBe(true)
		t.expect(HeartwoodLogic.shouldStamp(player)).toBe(false)
		t.expect(player.areas.inner).toBe(1765190000)
	end)

	t.test("SCAR-04-AC2 never re-locks: stamped at 84 of 120, open when the set grows to 148", function()
		local ids = idsOf(c120)
		local p = profileFound(ids, 84)
		t.expect(HeartwoodLogic.shouldStamp(p, c120)).toBe(true)
		t.expect(HeartwoodLogic.stamp(p, 1765190000.7)).toBe(true)
		t.expect(p.areas.inner).toBe(1765190000)
		-- a second check: open, nothing to stamp, the stamp unchanged
		t.expect(HeartwoodLogic.stamp(p, 1765199999)).toBe(false)
		t.expect(p.areas.inner).toBe(1765190000)
		t.expect(HeartwoodLogic.shouldStamp(p, c120)).toBe(false)
		-- the content update: the set grows to 148 (target 104) with the same 84 found
		local grown = HeartwoodLogic.progress(p, c148)
		t.expect(`{grown.found}/{grown.need}/{grown.meets}/{grown.open}`).toBe("84/104/false/true")
		t.expect(HeartwoodLogic.opens(p, c148)).toBe(true)
		t.expect(HeartwoodLogic.shouldStamp(p, c148)).toBe(false)
		-- reaching it also needs the Scar; the stamp stays while the Scar is locked
		t.expect(HeartwoodLogic.reachable({ birch = true }, p.areas)).toBe(false)
		t.expect(HeartwoodLogic.reachable({ birch = true, sanctum = true }, p.areas)).toBe(true)
		t.expect(HeartwoodLogic.reachable({ sanctum = true }, {})).toBe(false)
		t.expect(HeartwoodLogic.reachable({ sanctum = true }, nil)).toBe(false)
		-- a broken `areas` is rebuilt by the stamp; garbage time stamps 0
		local q: any = profileFound(ids, 84)
		q.areas = "x"
		t.expect(HeartwoodLogic.stamp(q, 0 / 0)).toBe(true)
		t.expect(q.areas.inner).toBe(0)
		t.expect(HeartwoodLogic.isOpen(q.areas)).toBe(true)
	end)

	t.test("SCAR-04-AC2 sanitize keeps only known area ids with whole-number stamps", function()
		local function run(areas: any): (any, { string })
			local data = { areas = areas }
			local repaired = HeartwoodLogic.sanitize(data)
			return data.areas, repaired
		end
		-- missing: left for the template fill, nothing repaired; clean: nothing repaired
		local a, r = run(nil)
		t.expect(a).toBe(nil)
		t.expect(#r).toBe(0)
		a, r = run({ inner = 1765190000 })
		t.expect(a.inner).toBe(1765190000)
		t.expect(#r).toBe(0)
		a, r = run({ inner = 0 })
		t.expect(a.inner).toBe(0)
		t.expect(#r).toBe(0)
		-- not a table
		local scalars: { any } = { "x", 5, true }
		for _, bad in scalars do
			a, r = run(bad)
			t.expect(type(a) == "table" and next(a) == nil).toBe(true)
			t.expect(table.concat(r, ",")).toBe("areas")
		end
		-- bad stamps and unknown ids go; a good stamp stays beside them
		local stamps: { any } = { -1, 1.5, 0 / 0, math.huge, -math.huge, "1765190000", true, {} }
		for _, bad in stamps do
			a, r = run({ inner = bad })
			t.expect(`{tostring(bad)}:{a.inner}`).toBe(`{tostring(bad)}:nil`)
			t.expect(#r).toBe(1)
		end
		a, r = run({ inner = 1765190000, outer = 5, [1] = 7, sky = 1765190001 })
		t.expect(a.inner).toBe(1765190000)
		t.expect(a.outer).toBe(nil)
		t.expect(a.sky).toBe(nil)
		t.expect(a[1]).toBe(nil)
		t.expect(#r).toBe(3)
	end)

	t.test("SCAR-04-AC2 the server's load path (Migrate.run, sanitize) keeps and repairs areas", function()
		local Migrate =
			require(ServerScriptService:WaitForChild("Server"):WaitForChild("Data"):WaitForChild("Migrate")) :: any
		local Template = require(ServerScriptService.Server.Data.Template) :: any
		t.expect(type(Template.areas) == "table" and next(Template.areas) == nil).toBe(true)
		-- a deep copy: Migrate.sanitize repairs nested tables (stats, titles), and a shallow clone
		-- would write those repairs into the shared Template and leak into later specs (Titles.spec)
		local function deep(value: any): any
			if type(value) ~= "table" then
				return value
			end
			local c = {}
			for k, x in value do
				c[k] = deep(x)
			end
			return c
		end
		local function load(areas: any): (any, { string })
			local data = deep(Template)
			data.zones = { birch = true }
			data.areas = areas
			Migrate.run(data)
			return data, Migrate.sanitize(data)
		end
		local data, repaired = load({ inner = 1765190000 })
		t.expect(data.areas.inner).toBe(1765190000)
		t.expect(#repaired).toBe(0)
		data, repaired = load({ inner = -3, junk = 1 })
		t.expect(data.areas.inner).toBe(nil)
		t.expect(data.areas.junk).toBe(nil)
		t.expect(#repaired).toBe(2)
		data, repaired = load(nil) -- an older save: Migrate.run's template fill adds an empty one
		t.expect(type(data.areas) == "table" and next(data.areas) == nil).toBe(true)
		t.expect(#repaired).toBe(0)
		t.expect(data.version).toBe(Migrate.CURRENT) -- additive: no schema bump (rev 147)
	end)

	t.test("SCAR-04-AC2 the load check stamps a qualifying profile once; a closed one is left alone", function()
		-- the live catalogue (the server's default): past its target, and one below it
		local ids = liveIds
		local p = profileFound(ids, math.min(#ids, liveNeed + 9))
		local stamps = 0
		for _ = 1, 3 do -- three loads
			if HeartwoodLogic.shouldStamp(p) and HeartwoodLogic.stamp(p, 1765190000) then
				stamps += 1
			end
		end
		t.expect(stamps).toBe(1)
		local closed = profileFound(ids, liveNeed - 1)
		t.expect(HeartwoodLogic.shouldStamp(closed)).toBe(false)
		t.expect(next(closed.areas)).toBe(nil)
	end)

	t.test("SCAR-04-AC2 rev 154: a profile between 70 % and 75 % opens on its next load; stamped stay open", function()
		-- the live catalogue: rev 147's 75 % target and today's 70 % one (111 and 104 of 148 after BST-00)
		local ids = liveIds
		local old75 = math.ceil(75 * #ids / 100)
		t.expect(liveNeed < old75).toBe(true)
		-- found one short of the old 75 % and never stamped (closed under rev 147): the load check stamps
		-- it once, quietly (Zones.checkHeartwood on PlayerData.onLoaded runs exactly this rule)
		local between = profileFound(ids, old75 - 1)
		t.expect(HeartwoodLogic.isOpen(between.areas)).toBe(false)
		local stamps = 0
		for _ = 1, 3 do -- three loads
			if HeartwoodLogic.shouldStamp(between) and HeartwoodLogic.stamp(between, 1765190000) then
				stamps += 1
			end
		end
		t.expect(stamps).toBe(1)
		t.expect(between.areas.inner).toBe(1765190000)
		-- exactly at the new target opens too; one below it stays closed
		t.expect(HeartwoodLogic.shouldStamp(profileFound(ids, liveNeed))).toBe(true)
		t.expect(HeartwoodLogic.opens(profileFound(ids, liveNeed - 1))).toBe(false)
		-- a profile stamped under any earlier rule stays open below today's target (never re-locks)
		local stamped = profileFound(ids, liveNeed - 20)
		stamped.areas = { inner = 1765100000 }
		t.expect(HeartwoodLogic.opens(stamped)).toBe(true)
		t.expect(HeartwoodLogic.shouldStamp(stamped)).toBe(false)
		t.expect(HeartwoodLogic.stamp(stamped, 1765190000)).toBe(false)
		t.expect(stamped.areas.inner).toBe(1765100000)
	end)

	-- AC3 ---------------------------------------------------------------------------------------------------

	t.test("SCAR-04-AC3 HeartwoodLayout: 300 x 340 at x -150..150, z -3906..-4246, the gate at x 0", function()
		local r = HeartwoodLayout.RECT
		t.expect(`{r.minX},{r.maxX},{r.minZ},{r.maxZ}`).toBe("-150,150,-4246,-3906")
		t.expect(same(HeartwoodLayout.CENTRE, v(0, 0, -4076))).toBe(true)
		t.expect(HeartwoodLayout.SIZE).toBe(Vector2.new(300, 340))
		t.expect(HeartwoodLayout.PART).toBe("inner")
		t.expect(HeartwoodLayout.ZONE).toBe(scar.id)
		-- the gate: the standard size, through the Scar's far wall (z -3882..-3906) at its axis
		t.expect(HeartwoodLayout.GATE_WIDTH).toBe(HubLayout.GATE_WIDTH)
		t.expect(HeartwoodLayout.GATE_TOP).toBe(WorldLimits.GATE_TOP)
		t.expect(HeartwoodLayout.GATE_X).toBe(scar.origin.X)
		t.expect(HeartwoodLayout.GATE_Z).toBe(-3894)
		t.expect(Biomes.exitZ(scar)).toBe(-3882)
		local p = HeartwoodLayout.PASSAGE
		t.expect(`{p.minX},{p.maxX},{p.minZ},{p.maxZ}`).toBe("-18,18,-3903,-3885")
		-- the wall faces: zone walls (18 thick on border lines), 3 studs past the footprint at both ends
		t.expect(HeartwoodLayout.WALL_THICK).toBe(WorldLimits.ZONE_WALL_THICK)
		local f = HeartwoodLayout.FACES
		t.expect(`{f.minX},{f.maxX},{f.minZ},{f.maxZ}`).toBe("-150,150,-4249,-3903")
		t.expect(p.maxZ).toBe(WorldLimits.zoneRect(scar).minZ) -- the Scar's far wall face
		t.expect(p.minZ).toBe(f.maxZ)
		-- the seal: across the passage mouth on the Scar side, its face proud of the wall face
		local seal = HeartwoodLayout.SEAL_CFRAME
		local half = HeartwoodLayout.SEAL_SIZE / 2
		-- (Vector3 holds float32: about 2e-4 of rounding at z -3887)
		t.expect(math.abs(seal.Position.Z + half.Z - (p.maxZ + HeartwoodLayout.SEAL_PROUD)) < 1e-3).toBe(true)
		t.expect(seal.Position.Z - half.Z > p.minZ).toBe(true)
		t.expect(HeartwoodLayout.SEAL_SIZE.X).toBe(HeartwoodLayout.GATE_WIDTH)
		t.expect(seal.Position.Y - half.Y).toBe(0)
		-- arrival, entry band, tree, court and field inside the rect; the court a short walk from the gate
		-- (owner 2026-12-09: the three-times tree stands at the centre, the court between it and the gate)
		local function inside(pos: Vector3): boolean
			return HeartwoodLayout.inRect(r, pos.X, pos.Z)
		end
		t.expect(inside(HeartwoodLayout.ARRIVAL.Position)).toBe(true)
		t.expect(inside(HeartwoodLayout.TREE)).toBe(true)
		local court = HeartwoodLayout.COURT
		t.expect(court.radius).toBe(34)
		t.expect(inside(court.centre + v(court.radius, 0, court.radius))).toBe(true)
		t.expect(inside(court.centre - v(court.radius, 0, court.radius))).toBe(true)
		local walk = (court.centre - v(HeartwoodLayout.GATE_X, 0, r.maxZ)).Magnitude
		t.expect(walk > 60 and walk < 110).toBe(true)
		t.expect((HeartwoodLayout.TREE - HeartwoodLayout.CENTRE).Magnitude < 1e-3).toBe(true)
		t.expect((court.centre - HeartwoodLayout.TREE).Magnitude > court.radius + 57).toBe(true)
		-- the crater's side is a fixed layout value (Studio QA 2026-12-09, V38): the live game's, the left
		t.expect(HeartwoodLayout.CRATER_SIDE).toBe(-1)
		for _, rr in { HeartwoodLayout.ENTRY_BAND, HeartwoodLayout.FIELD_RECT } do
			t.expect(rr.minX >= r.minX and rr.maxX <= r.maxX and rr.minZ >= r.minZ and rr.maxZ <= r.maxZ).toBe(true)
		end
		t.expect(HeartwoodLayout.FIELD_BLOCKS).toBe(16)
		t.expect(HeartwoodLayout.fieldSpot(court.centre)).toBe(false)
		t.expect(HeartwoodLayout.fieldSpot(HeartwoodLayout.TREE + v(20, 0, 0))).toBe(false)
		t.expect(HeartwoodLayout.fieldSpot(v(-100, 0, -3990))).toBe(true)
		t.expect(HeartwoodLayout.fieldSpot(v(-149, 0, -3990))).toBe(false) -- too near a wall
	end)

	t.test("SCAR-04-AC3 WorldLimits: 19 boxes, the Heartwood and its passage in, past its walls out", function()
		t.expect(#WorldLimits.BOXES).toBe(19)
		local ids = {}
		for _, b in WorldLimits.BOXES do
			table.insert(ids, b.id)
		end
		t.expect(ids[18]).toBe("inner")
		t.expect(ids[19]).toBe("gate_inner")
		local S = WorldLimits.SLACK
		local f = WorldLimits.heartwoodRect()
		local p = WorldLimits.heartwoodPassage()
		t.expect(p.top).toBe(WorldLimits.GATE_TOP)
		local function inWorld(label: string, pos: Vector3, want: boolean)
			t.expect(`{label} {pos}: {WorldLimits.inWorld(pos)}`).toBe(`{label} {pos}: {want}`)
		end
		-- the whole §7 rect, its corners and centre, the arrival, the court and a jump up
		local r = HeartwoodLayout.RECT
		for _, c in
			{ v(r.minX, ROOT, r.minZ), v(r.maxX, ROOT, r.minZ), v(r.minX, ROOT, r.maxZ), v(r.maxX, ROOT, r.maxZ) }
		do
			inWorld("Heartwood corner", c, true)
		end
		inWorld("Heartwood centre", HeartwoodLayout.CENTRE + v(0, ROOT, 0), true)
		inWorld("Heartwood arrival", HeartwoodLayout.ARRIVAL.Position, true)
		inWorld("the court", HeartwoodLayout.COURT.centre + v(0, ROOT, 0), true)
		inWorld("high on a root", HeartwoodLayout.TREE + v(30, 28 + ROOT + 7.5, 0), true)
		-- the walk from the Scar through the gate into the Heartwood: every stud inside
		for z = WorldLimits.zoneRect(scar).minZ + 6, r.maxZ - 6, -1 do
			inWorld("walk through the Heartwood gate", v(0, ROOT, z), true)
		end
		inWorld("passage west side", v(p.minX + 1, ROOT, (p.minZ + p.maxZ) / 2), true)
		inWorld("passage east side", v(p.maxX - 1, ROOT, (p.minZ + p.maxZ) / 2), true)
		t.expect(WorldLimits.boxAt(v(0, ROOT, (p.minZ + p.maxZ) / 2))).toBe("gate_inner")
		t.expect(WorldLimits.boxAt(HeartwoodLayout.CENTRE + v(0, ROOT, 0))).toBe("inner")
		-- past its walls, in the Scar's far wall beside the gate, over the gate's lid, under the ground
		local out = S + 1
		inWorld("past the Heartwood's west wall", v(f.minX - out, ROOT, -4076), false)
		inWorld("past the Heartwood's east wall", v(f.maxX + out, ROOT, -4076), false)
		inWorld("past the Heartwood's far wall", v(0, ROOT, f.minZ - out), false)
		inWorld("in the far wall beside the gate (west)", v(p.minX - out, ROOT, (p.minZ + p.maxZ) / 2), false)
		inWorld("in the far wall beside the gate (east)", v(p.maxX + out, ROOT, (p.minZ + p.maxZ) / 2), false)
		inWorld("over the Heartwood gate's lid", v(0, WorldLimits.GATE_TOP + 1, (p.minZ + p.maxZ) / 2), false)
		inWorld("above the Heartwood", HeartwoodLayout.CENTRE + v(0, WorldLimits.CEILING + 1, 0), false)
		inWorld("under the Heartwood", HeartwoodLayout.CENTRE + v(0, WorldLimits.FLOOR - 1, 0), false)
		-- the Scar's side walls do not open: beside the Scar past its east wall, level with the Heartwood's entry
		inWorld("past the Scar's east wall", v(WorldLimits.zoneRect(scar).maxX + out, ROOT, -3870), false)
	end)

	t.test("SCAR-04-AC3 ZoneLogic: areaAt sanctum, partAt inner, allowed only with areas.inner", function()
		local inHeart = HeartwoodLayout.CENTRE + v(0, ROOT, 0)
		local p = HeartwoodLayout.PASSAGE
		local inPassage = v(0, ROOT, (p.minZ + p.maxZ) / 2)
		local inScar = HubLayout.zoneArrival(scar.id).Position
		local atSeal = v(0, ROOT, p.maxZ + 0.6) -- pressed against the seal on the Scar side
		t.expect(ZoneLogic.areaAt(inHeart)).toBe(scar.id)
		t.expect(ZoneLogic.partAt(inHeart)).toBe("inner")
		t.expect(ZoneLogic.areaAt(inPassage)).toBe(nil) -- a border, like every gate passage
		t.expect(ZoneLogic.partAt(inPassage)).toBe("inner")
		t.expect(ZoneLogic.partAt(inScar)).toBe(nil)
		t.expect(ZoneLogic.partAt(atSeal)).toBe(nil)
		t.expect(ZoneLogic.partAt(v(0, ROOT, 0))).toBe(nil)
		-- the part's walkable rect for the catch leash (CatchLogic.bounds' shape)
		local centre, size = ZoneLogic.partBounds("inner")
		t.expect(same(centre, HeartwoodLayout.CENTRE)).toBe(true)
		t.expect(size).toBe(Vector2.new(300, 340))
		t.expect(ZoneLogic.partBounds("sky")).toBe(nil)
		local all: { [string]: boolean } = {}
		for _, b in Biomes.list do
			all[b.id] = true
		end
		local stamped = { inner = 1765190000 }
		for _, pos in { inHeart, inPassage } do
			t.expect(ZoneLogic.allowed(pos, all)).toBe(false) -- no areas at all
			t.expect(ZoneLogic.allowed(pos, all, {})).toBe(false)
			t.expect(ZoneLogic.allowed(pos, all, { inner = -1 })).toBe(false)
			t.expect(ZoneLogic.allowed(pos, { birch = true }, stamped)).toBe(false) -- the Scar locked
			t.expect(ZoneLogic.allowed(pos, all, stamped)).toBe(true)
		end
		-- the Scar itself and the spot at the seal stay as they were
		t.expect(ZoneLogic.allowed(inScar, all, {})).toBe(true)
		t.expect(ZoneLogic.allowed(atSeal, all, {})).toBe(true)
		t.expect(ZoneLogic.allowed(inScar, { birch = true }, stamped)).toBe(false)
		-- safe spots: the Heartwood only while open, its passage never
		t.expect(ZoneLogic.safe(inHeart, all, stamped)).toBe(true)
		t.expect(ZoneLogic.safe(inHeart, all, {})).toBe(false)
		t.expect(ZoneLogic.safe(inPassage, all, stamped)).toBe(false)
		t.expect(ZoneLogic.safe(HeartwoodLayout.ARRIVAL.Position, all, stamped)).toBe(true)
	end)

	t.test("SCAR-04-AC3 R13 presence: a closed player in the Heartwood goes back at once (part)", function()
		local all: { [string]: boolean } = {}
		for _, b in Biomes.list do
			all[b.id] = true
		end
		local home = HubLayout.base(1).spawn.Position
		local inScar = HubLayout.zoneArrival(scar.id).Position
		local inHeart = HeartwoodLayout.ARRIVAL.Position
		local p = HeartwoodLayout.PASSAGE
		local inPassage = v(0, ROOT, (p.minZ + p.maxZ) / 2)
		for _, pos in { inHeart, inPassage, inHeart + v(0, 150, 0) } do
			-- closed: back to the last safe spot in the Scar at once (no grace), reason "part"
			local target, keep, why = ZoneLogic.presence(pos, all, inScar, home, nil, {})
			t.expect(same(target, inScar)).toBe(true)
			t.expect(same(keep, inScar)).toBe(true)
			t.expect(why).toBe("part")
			-- without areas: the same
			target, keep, why = ZoneLogic.presence(pos, all, inScar, home)
			t.expect(same(target, inScar)).toBe(true)
			t.expect(why).toBe("part")
			-- no safe spot: home
			target, keep, why = ZoneLogic.presence(pos, all, nil, home, nil, {})
			t.expect(same(target, home)).toBe(true)
			t.expect(why).toBe("part")
		end
		-- a last spot in a Heartwood that is closed now is no safe spot: home
		local target, _, why = ZoneLogic.presence(inHeart, all, inHeart, home, nil, {})
		t.expect(same(target, home)).toBe(true)
		t.expect(why).toBe("part")
		-- open: stays; the Heartwood becomes the last safe spot, its passage never does
		local stamped = { inner = 1765190000 }
		local keep
		target, keep, why = ZoneLogic.presence(inHeart, all, inScar, home, nil, stamped)
		t.expect(target).toBe(nil)
		t.expect(why).toBe(nil)
		t.expect(same(keep, inHeart)).toBe(true)
		target, keep, why = ZoneLogic.presence(inPassage, all, inScar, home, nil, stamped)
		t.expect(target).toBe(nil)
		t.expect(same(keep, inScar)).toBe(true)
		-- stamped but the Scar locked (sanitize keeps the stamp): still back at once
		target, _, why = ZoneLogic.presence(inHeart, { birch = true }, nil, home, nil, stamped)
		t.expect(same(target, home)).toBe(true)
		t.expect(why).toBe("part")
		-- a locked zone keeps its own reason
		local inAmber = HubLayout.zoneArrival("amber").Position
		target, _, why = ZoneLogic.presence(inAmber, { birch = true }, nil, home, nil, stamped)
		t.expect(why).toBe("zone")
	end)

	t.test("SCAR-04 no remote opens the Heartwood", function()
		for _, list in { Net.EVENTS, Net.UNRELIABLE, Net.FUNCTIONS } do
			for _, name in list do
				local l = string.lower(name)
				local hit = string.find(l, "heartwood") ~= nil or string.find(l, "area") ~= nil
				t.expect(`{name}:{hit}`).toBe(`{name}:false`)
			end
		end
	end)

	-- AC4, AC5 (engine) ------------------------------------------------------------------------------------

	local function engine(): (Player, { [string]: any })
		local p = QaTarget.player()
		local c = p and p.Character
		if not RunService:IsRunning() or not p or not c or not c:FindFirstChild("HumanoidRootPart") then
			t.skip("needs Play with a player")
		end
		local Server = ServerScriptService:WaitForChild("Server")
		return p :: Player,
			{
				Zones = require(Server.Systems.Zones) :: any,
				Movement = require(Server.Systems.Movement) :: any,
				Pets = require(Server.Systems.Pets) :: any,
				PlayerData = require(Server.Data.PlayerData) :: any,
				Analytics = require(Server.Analytics) :: any,
			}
	end

	-- runs `body` with the player's zones, areas, album and position restored afterwards
	local function withRestore(p: Player, s: { [string]: any }, body: (prof: any, root: BasePart) -> ())
		local prof = s.PlayerData.get(p)
		t.expect(prof ~= nil).toBe(true)
		local character = p.Character :: Model
		local root = character:FindFirstChild("HumanoidRootPart") :: BasePart
		local saved = {
			zones = table.clone(prof.zones),
			areas = table.clone(prof.areas or {}),
			album = prof.album,
			cf = character:GetPivot(),
		}
		s.PlayerData.markQA(p)
		local ok, err = pcall(body :: any, prof, root)
		prof.zones = saved.zones
		prof.areas = saved.areas
		prof.album = saved.album
		s.Analytics.setBackend(nil)
		character:PivotTo(saved.cf)
		s.Movement.reset(p)
		if not ok then
			error(err, 0)
		end
	end

	local function allZones(): { [string]: boolean }
		local all: { [string]: boolean } = {}
		for _, b in Biomes.list do
			all[b.id] = true
		end
		return all
	end

	t.test("SCAR-04-AC4 server: a closed player is back in the Scar at once and refused by R21", function()
		local p, s = engine()
		withRestore(p, s, function(prof, root)
			prof.zones = allZones()
			prof.areas = {}
			s.Zones.moveForQA(p, scar.id)
			task.wait(0.3)
			s.Zones.checkPresence(p) -- the Scar's arrival becomes the last safe spot
			t.expect(s.Zones.moveForQA(p, "inner") ~= nil).toBe(true)
			t.expect(ZoneLogic.partAt(root.Position)).toBe("inner")
			-- R21: nothing counts from there (ring ticks, traces, unlocks)
			local valid = s.Movement.check(p)
			t.expect(valid).toBe(false)
			-- the server's own 1 Hz check returns it at once (within one period)
			local t0 = os.clock()
			local back: number? = nil
			while os.clock() - t0 < 2.5 do
				task.wait(0.05)
				if ZoneLogic.partAt(root.Position) == nil then
					back = os.clock() - t0
					break
				end
			end
			t.expect(back ~= nil and back <= 1.6).toBe(true)
			t.expect(ZoneLogic.areaAt(root.Position)).toBe(scar.id)
			local st = s.Zones.state(p)
			t.expect(st.lastReturnWhy).toBe("part")
			t.expect(st.lastReturnFrom).toBe("inner")
			t.expect(st.lastSafeArea).toBe(scar.id)
		end)
	end)

	t.test("SCAR-04-AC4 server: an open player stays in the Heartwood and passes R21", function()
		local p, s = engine()
		withRestore(p, s, function(prof, root)
			prof.zones = allZones()
			prof.areas = { inner = os.time() }
			t.expect(s.Zones.moveForQA(p, "inner") ~= nil).toBe(true)
			task.wait(0.3)
			t.expect(s.Zones.checkPresence(p)).toBe(false)
			local valid = s.Movement.check(p)
			t.expect(valid).toBe(true)
			task.wait(1.5) -- the 1 Hz loop leaves it there
			t.expect(ZoneLogic.partAt(root.Position)).toBe("inner")
			t.expect(s.Zones.state(p).part).toBe("inner")
		end)
	end)

	t.test("SCAR-04-AC5 server: the target's discovery opens it once, one toast, one event, Need", function()
		local p, s = engine()
		withRestore(p, s, function(prof, _root)
			local events = {}
			s.Analytics.setBackend({
				onboarding = function() end,
				economy = function() end,
				custom = function(_player: any, name: string, value: number, fields: any)
					if name == "HeartwoodOpened" then
						table.insert(events, { value = value, fields = fields })
					end
				end,
			})
			prof.zones = allZones()
			prof.areas = {}
			local need = s.Zones.heartwoodNeed()
			local ids = idsOf(today)
			t.expect(need).toBe(HeartwoodLogic.target(#ids))
			-- one below the target: a load check opens nothing
			prof.album = profileFound(ids, need - 1).album
			local before = s.Zones.state(p)
			t.expect(s.Zones.checkHeartwood(p, true)).toBe(false)
			t.expect(prof.areas.inner).toBe(nil)
			-- the target's species is discovered (a grant, a trade or QA all go through Pets.discover)
			t.expect(s.Pets.discover(prof, { sp = ids[need], sz = 1, va = "normal" })).toBe(true)
			task.wait(0.2) -- the hook is deferred
			t.expect(HeartwoodLogic.isOpen(prof.areas)).toBe(true)
			local stamp = prof.areas.inner
			-- one more discovery and a load check: no second opening, toast or event
			s.Pets.discover(prof, { sp = ids[need + 1], sz = 1, va = "normal" })
			task.wait(0.2)
			t.expect(s.Zones.checkHeartwood(p, true)).toBe(false)
			t.expect(prof.areas.inner).toBe(stamp)
			local after = s.Zones.state(p)
			t.expect(after.heartwoodOpened - before.heartwoodOpened).toBe(1)
			t.expect(after.heartwoodToasts - before.heartwoodToasts).toBe(1)
			t.expect(#events).toBe(1)
			t.expect(events[1].value).toBe(need)
			-- the gate carries the target
			local CollectionService = game:GetService("CollectionService")
			local gates = CollectionService:GetTagged(HeartwoodLayout.GATE_TAG)
			t.expect(#gates).toBe(1)
			t.expect(gates[1]:GetAttribute("Need")).toBe(need)
		end)
	end)
end
