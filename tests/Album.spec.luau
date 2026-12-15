--!strict
-- ALB-01 Bestiary (GAME_SPEC §4 Bestiary, rev 35). Unit: AC1 the odds of every zone and block class
-- add up to 100.00 % and equal a direct computation from EconomyData (and a seeded sample of the real
-- spawn roll); AC4 fixed numbers 1-120 in §4 order and a view that carries only the number of an
-- undiscovered species at L0 and never its id or name; AC5 a found species shows every line at once
-- (rev 81; conditions with a fixture), its variant chances at L4, caught looks only (the unfound
-- reveal table: tests/BestiaryResearch.spec); AC6 research is the Upgrades track
-- "bestiary" (prices, refusals, card texts) and no Bestiary remote buys or acts; milestones (rev 151:
-- no Embers; the 140-found milestone pays an Income Rush), the rounding. Engine (Play with a player,
-- t.skip otherwise): AC2 a pet traded away stays discovered with 0 owned; AC3 the 10th Birch species
-- pays its milestone (income and Coins) and no Ember (rev 151); the 140-found Income Rush is granted
-- once; AC6 a research purchase in Upgrades spends once through the "Bestiary" sink.

local QaTarget = require(script.Parent.QaTarget) :: any
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- Engine services, read only when a test needs them (the offline Lune runner has none).
local function service(name: string): any
	local ok, s = pcall(function()
		return game:GetService(name)
	end)
	return if ok then s else nil
end

local Shared = ReplicatedStorage:WaitForChild("Shared")
local EconomyData = require(Shared.Config.EconomyData) :: any
local Biomes = require(Shared.Config.Biomes) :: any
local Rarities = require(Shared.Config.Rarities) :: any
local PetsConfig = require(Shared.Config.Pets) :: any
local WeatherData = require(Shared.Config.WeatherData) :: any
local IceLogic = require(Shared.Logic.IceLogic) :: any
local IceSpawnLogic = require(Shared.Logic.IceSpawnLogic) :: any
local AlbumLogic = require(Shared.Logic.AlbumLogic) :: any
local UpgradeLogic = require(Shared.Logic.UpgradeLogic) :: any
local UiText = require(Shared.Config.UiText) :: any

local function close(a: number?, b: number, eps: number?): boolean
	return type(a) == "number" and math.abs(a - b) <= (eps or 1e-9)
end

-- species of a zone by Bestiary number
local function zoneSpecies(biomeId: string): { any }
	local list = table.clone(PetsConfig.byBiome[biomeId])
	table.sort(list, function(a: any, b: any): boolean
		return a.number < b.number
	end)
	return list
end

local function albumOf(ids: { string }, looks: { [string]: { string } }?): { [string]: any }
	local album: { [string]: any } = {}
	for _, id in ids do
		local v: { [string]: boolean } = { base = true }
		if looks and looks[id] then
			for _, k in looks[id] do
				v[k] = true
			end
		end
		album[id] = { d = true, v = v }
	end
	return album
end

local function profile(fields: { [string]: any }): { [string]: any }
	local p: { [string]: any } = {
		coins = 0,
		heater = 1,
		album = {},
		pets = {},
		milestones = {},
		embers = 0,
		bestiaryLevel = 0,
		zones = { [Biomes.starter.id] = true },
		stats = { freed = 0 },
	}
	for k, v in fields do
		p[k] = v
	end
	return p
end

-- The odds straight from EconomyData (independent of AlbumLogic and IceLogic): per-spawn class
-- weights of the classes the zone allows (cap not 0), times the class's rarity weights for tiers the
-- zone has, species uniform among those of the tier the class may hold (rev 38: the species' size
-- class's minBlock is this class or smaller); a tier with none moves to the nearest tier of the zone
-- that has one, the more common on a tie.
local function directOdds(biomeId: string): { [string]: number }
	local zoneIndex = Biomes.get(biomeId).index
	local zone = EconomyData.zones[zoneIndex]
	local caps = zone.spawnCaps or {}
	local classTotal = 0
	for _, c in EconomyData.classes do
		if caps[c.id] ~= 0 and c.spawnWeight > 0 then
			classTotal += c.spawnWeight
		end
	end
	local classOrder: { [string]: number } = {}
	for k, c in EconomyData.classes do
		classOrder[c.id] = k
	end
	local out: { [string]: number } = {}
	for _, c in EconomyData.classes do
		if caps[c.id] ~= 0 and c.spawnWeight > 0 then
			local share = c.spawnWeight / classTotal
			local wTotal = 0
			for i, w in c.weights do
				if w > 0 and (zone.mix[i] or 0) > 0 then
					wTotal += w
				end
			end
			local function fits(rarity: string): { any }
				local list = {}
				for _, sp in PetsConfig.byBiomeRarity[biomeId][rarity] or {} do
					local need = PetsConfig.sizeClassById[sp.sizeClass].minBlock
					local needOrder = 0
					for k, cc in EconomyData.classes do
						if cc.id == need then
							needOrder = k
						end
					end
					if needOrder <= classOrder[c.id] then
						table.insert(list, sp)
					end
				end
				return list
			end
			for i, w in c.weights do
				if w > 0 and (zone.mix[i] or 0) > 0 then
					local list = fits(Rarities.list[i].id)
					local d = 1
					while #list == 0 and d < #Rarities.list do
						for _, j in { i - d, i + d } do
							if #list == 0 and Rarities.list[j] and (zone.mix[j] or 0) > 0 then
								list = fits(Rarities.list[j].id)
							end
						end
						d += 1
					end
					for _, sp in list do
						out[sp.id] = (out[sp.id] or 0) + share * (w / wTotal) / #list
					end
				end
			end
		end
	end
	return out
end

local function sumRows(rows: { any }): number
	local s = 0
	for _, r in rows do
		s += r.h
	end
	return s
end

-- every string (keys and values) in a payload, recursively
local function strings(value: any, out: { [string]: boolean })
	if type(value) == "string" then
		out[value] = true
	elseif type(value) == "table" then
		for k, v in value do
			strings(k, out)
			strings(v, out)
		end
	end
end

return function(t: any)
	-- AC4: numbers -------------------------------------------------------------------------------------
	t.test("ALB-01-AC4 fixed numbers 1-120 in §4 order: zone, then rarity, then catalogue", function()
		-- rev 145: Glimmeye takes the next number, 121, at the end (numbers are never reordered); rev 148:
		-- #122-#152 appended (BST-00-AC1); spec rev 159 (before release): the shelved Mimic Crate (#131) left
		-- the numbering, so rev 148's species are #122-#151 with no gap
		t.expect(AlbumLogic.TOTAL).toBe(169)
		t.expect(#PetsConfig.list).toBe(169)
		local seen: { [number]: string } = {}
		for _, sp in PetsConfig.list do
			t.expect(type(sp.number) == "number" and sp.number >= 1 and sp.number <= 169).toBe(true)
			t.expect(seen[sp.number]).toBe(nil)
			seen[sp.number] = sp.id
			t.expect(PetsConfig.byNumber[sp.number]).toBe(sp)
		end
		-- order (the release 120, then rev 148's #122-#151): zone chain order first, then rarity tier,
		-- never backwards
		for _, range in { { 1, 120 }, { 122, 151 } } do
			local prevZone, prevRarity = 0, 0
			for n = range[1], range[2] do
				local sp = PetsConfig.byNumber[n]
				local z = Biomes.get(sp.biome).index
				local r = Rarities.get(sp.rarity).index or table.find(Rarities.list, Rarities.get(sp.rarity))
				local okOrder = z > prevZone or (z == prevZone and r >= prevRarity)
				t.expect(`{n}:{okOrder}`).toBe(`{n}:true`)
				if z > prevZone then
					prevRarity = 0
				end
				prevZone, prevRarity = z, r
			end
		end
		-- pinned: a change of these is a change of every player's Bestiary numbers
		t.expect(PetsConfig.NUMBERED[1]).toBe("birch_fawn")
		t.expect(PetsConfig.NUMBERED[15]).toBe("elderbark_bear")
		t.expect(PetsConfig.NUMBERED[16]).toBe("dusty_mole")
		t.expect(PetsConfig.NUMBERED[60]).toBe("nightveil_kitsune")
		t.expect(PetsConfig.NUMBERED[105]).toBe("eclipse_owlbear")
		t.expect(PetsConfig.NUMBERED[120]).toBe("lanternwhale")
		t.expect(PetsConfig.NUMBERED[121]).toBe("glimmeye")
		-- rev 148 (BST-00-AC1, docs/notes/BESTIARY-148.json; owner 2026-12-08: Honey Queen Epic): number,
		-- id, name, zone, rarity and size class of every new species; rev 159: without the shelved Mimic
		-- Crate (Config/Pets.SHELVED), which has no number
		local REV148 = {
			"sproutling|Sproutling|birch|common|tiny",
			"honey_queen|Honey Queen|birch|epic|medium",
			"jarling|Jarling|amber|rare|small",
			"glowball_scarab|Glowball Scarab|amber|rare|tiny",
			"tidepool_slime|Tidepool Slime|coral|common|small",
			"glowlure_angler|Glowlure Angler|coral|uncommon|tiny",
			"sap_slime|Sap Slime|pine|common|small",
			"will_o_wisp|Will-o'-Wisp|pine|rare|tiny",
			"cobble_golem|Cobble Golem|forge|common|small",
			"ironclad_golem|Ironclad Golem|forge|legendary|medium",
			"clockwork_centipede|Clockwork Centipede|forge|mythic|large",
			"glowcap_slime|Glowcap Slime|grotto|common|small",
			"capling|Capling|grotto|uncommon|tiny",
			"snapbloom|Snapbloom|grotto|epic|medium",
			"crowned_slime|Crowned Slime|grotto|mythic|medium",
			"frost_slime|Frost Slime|polar|common|small",
			"drift_pika|Drift Pika|polar|uncommon|tiny",
			"orrery_beetle|Orrery Beetle|polar|rare|tiny",
			"mist_steed|Mist Steed|polar|legendary|large",
			"gilded_slime|Gilded Slime|sanctum|common|small",
			"giltbun|Giltbun|sanctum|common|small",
			"shardling|Shardling|sanctum|uncommon|tiny",
			"glintfox|Glintfox|sanctum|uncommon|small",
			"lantern_watchcat|Lantern Watchcat|sanctum|rare|small",
			"prismquill|Prismquill|sanctum|rare|tiny",
			"radiant_sentinel|Radiant Sentinel|sanctum|epic|large",
			"gildhorn_stag|Gildhorn Stag|sanctum|epic|large",
			"shieldhorn|Shieldhorn|sanctum|legendary|large",
			"lumenbark_bear|Lumenbark Bear|sanctum|mythic|large",
			"wandering_bellshrine|Wandering Bellshrine|sanctum|divine|medium",
		}
		t.expect(#REV148).toBe(30)
		for i, want in REV148 do
			local n = 121 + i
			local sp = PetsConfig.byNumber[n]
			local have = if sp then `{sp.id}|{sp.name}|{sp.biome}|{sp.rarity}|{sp.sizeClass}` else "missing"
			t.expect(`#{n} {have}`).toBe(`#{n} {want}`)
		end
		-- rev 159: the numbers after the shelved #131 moved down one, so the list has no gap
		t.expect(PetsConfig.NUMBERED[130]).toBe("cobble_golem")
		t.expect(PetsConfig.NUMBERED[131]).toBe("ironclad_golem")
		t.expect(PetsConfig.NUMBERED[151]).toBe("wandering_bellshrine")
		t.expect(PetsConfig.NUMBERED[152]).toBe("moon_maid")
		t.expect(PetsConfig.NUMBERED[153]).toBe("cloud_courier")
		t.expect(PetsConfig.NUMBERED[154]).toBe("aurora_princess")
		t.expect(PetsConfig.NUMBERED[155]).toBe("sir_briar")
		t.expect(PetsConfig.NUMBERED[156]).toBe("kilncoil")
		t.expect(PetsConfig.NUMBERED[157]).toBe("caldera_titan")
		t.expect(PetsConfig.NUMBERED[168]).toBe("astrolabe_crane")
		t.expect(PetsConfig.NUMBERED[169]).toBe("veiled_eye")
		t.expect(PetsConfig.NUMBERED[170]).toBe(nil)
	end)

	-- Spec rev 159: a Bestiary entry saved before the Mimic Crate was shelved (development data; saves keep
	-- species ids, never numbers) is never counted, numbered, sent to the client.
	t.test("rev 159 a saved find of a shelved species counts nowhere and is never sent", function()
		local shelved = PetsConfig.byId.mimic_crate
		t.expect(PetsConfig.isShelved(shelved.id)).toBe(true)
		local birch = zoneSpecies(Biomes.starter.id)
		local found = { birch[1].id, shelved.id }
		local album = albumOf(found)
		t.expect(AlbumLogic.foundCount(album)).toBe(1)
		t.expect(AlbumLogic.foundByBiome(album)[shelved.biome]).toBe(0)
		for level = 0, AlbumLogic.MAX_LEVEL do
			local v = AlbumLogic.view(profile({ album = album, bestiaryLevel = level }))
			t.expect(#v.entries).toBe(169)
			t.expect(v.found).toBe(1)
			local sent: { [string]: boolean } = {}
			strings(v, sent)
			t.expect(sent[shelved.id] == true or sent[shelved.name] == true).toBe(false)
		end
	end)

	-- rev 51 (owner): the First Thaw stamp mechanic is gone; the view carries no stamp, even for an
	-- album saved with the "s1" key (Data/Migrate drops it on load)
	t.test("rev 51 the Bestiary view has no season stamp", function()
		local birch = zoneSpecies(Biomes.starter.id)
		local v = AlbumLogic.view(
			profile({ album = albumOf({ birch[1].id }, { [birch[1].id] = { "s1" } }), bestiaryLevel = 4 })
		)
		for _, e in v.entries do
			t.expect(e.stamp).toBe(nil)
		end
	end)

	t.test("ALB-01-AC4 an undiscovered species is only its number at L0; no level sends its id or name", function()
		local birch = zoneSpecies(Biomes.starter.id)
		local found = { birch[1].id, birch[2].id, birch[6].id }
		-- rev 81: never in an unfound entry, at any level
		local secret = { "id", "name", "rarity", "dex", "lore", "desc", "owned", "looks", "best" }
		for level = 0, AlbumLogic.MAX_LEVEL do
			local v = AlbumLogic.view(profile({ album = albumOf(found), bestiaryLevel = level }))
			t.expect(#v.entries).toBe(#PetsConfig.NUMBERED) -- rev 145: Glimmeye; rev 148: 152
			t.expect(v.found).toBe(3)
			for n, e in v.entries do
				t.expect(e.n).toBe(n)
				local isFound = table.find(found, PetsConfig.NUMBERED[n]) ~= nil
				if not isFound then
					local keys = {}
					for k in e do
						table.insert(keys, k)
					end
					if level == 0 then
						t.expect(`{n}:{table.concat(keys, ",")}`).toBe(`{n}:n`)
					end
					for _, k in secret do
						if e[k] ~= nil then
							error(`L{level} #{n} carries {k}`)
						end
					end
				else
					t.expect(e.id).toBe(PetsConfig.NUMBERED[n])
				end
			end
			-- nowhere in the payload: the id or name of any undiscovered species
			local all: { [string]: boolean } = {}
			strings(v, all)
			local leaks = {}
			for _, sp in PetsConfig.list do
				if not table.find(found, sp.id) and (all[sp.id] or all[sp.name]) then
					table.insert(leaks, sp.id)
				end
			end
			t.expect(`L{level}:{table.concat(leaks, ",")}`).toBe(`L{level}:`)
		end
		-- the Odds tab folds undiscovered species into one Unknown row without a count or a name
		local odds = AlbumLogic.oddsView(Biomes.starter.id, albumOf(found))
		local all: { [string]: boolean } = {}
		strings(odds, all)
		for _, sp in PetsConfig.list do
			if not table.find(found, sp.id) then
				t.expect(all[sp.id] == nil and all[sp.name] == nil).toBe(true)
			end
		end
		local last = odds.tables[1].rows[#odds.tables[1].rows]
		t.expect(last.unknown).toBe(true)
		t.expect(last.id).toBe(nil)
	end)

	-- AC1: odds -----------------------------------------------------------------------------------------
	t.test("ALB-01-AC1 every zone's odds equal the spawn table and show exactly 100.00 %", function()
		local bad = {}
		for _, b in Biomes.list do
			local odds = AlbumLogic.zoneOdds(b.id)
			local direct = directOdds(b.id)
			local sum = 0
			for spId, p in odds do
				sum += p
				if not close(p, direct[spId] or -1, 1e-12) then
					table.insert(bad, `{b.id}/{spId}`)
				end
			end
			for spId in direct do
				if odds[spId] == nil then
					table.insert(bad, `{b.id}/{spId} missing`)
				end
			end
			if not close(sum, 1, 1e-9) then
				table.insert(bad, `{b.id} sum {sum}`)
			end
			-- shown tables: every new block and each class, for no, some and all species found
			local zoneIds = {}
			for _, sp in zoneSpecies(b.id) do
				table.insert(zoneIds, sp.id)
			end
			local some = { zoneIds[1], zoneIds[#zoneIds], zoneIds[math.ceil(#zoneIds / 2)] }
			local sets: { [string]: { string } } = { none = {}, some = some, all = zoneIds }
			for label, found in sets do
				local view = AlbumLogic.oddsView(b.id, albumOf(found))
				local classShare = 0
				for i, tbl in view.tables do
					if sumRows(tbl.rows) ~= 10000 then
						table.insert(bad, `{b.id}/{label}/{tbl.class} shows {sumRows(tbl.rows)}`)
					end
					if i > 1 then
						classShare += tbl.share
					end
				end
				if classShare ~= 10000 then
					table.insert(bad, `{b.id}/{label} class shares {classShare}`)
				end
				if label == "all" then
					t.expect(view.tables[1].rows[#view.tables[1].rows].unknown).toBe(nil)
				end
			end
		end
		t.expect(table.concat(bad, "; ")).toBe("")
		-- the basis is the "fresh" per-spawn class share (IceSpawnLogic.classCounts), as GAME_SPEC says
		local shares = AlbumLogic.classShares(Biomes.starter.id)
		local counts = IceSpawnLogic.classCounts(Biomes.starter.id, "fresh")
		for classId, s in shares do
			t.expect(close(s, counts[classId] / IceSpawnLogic.PER_ZONE, 1e-12)).toBe(true)
		end
		t.expect(shares.titan).toBe(nil) -- Birch spawns no Titan or Core (rev 20)
		t.expect(shares.core).toBe(nil)
	end)

	t.test("ALB-01-AC1 a seeded sample of the real spawn roll matches the shown odds (Birch)", function()
		local biome = Biomes.starter.id
		local rng = Random.new(20261204)
		local N = 40000
		local hits: { [string]: number } = {}
		for _ = 1, N do
			local cls = IceSpawnLogic.pickClass(biome, {}, rng)
			local roll = IceLogic.rollClass(biome, cls, rng, 0)
			hits[roll.sp] = (hits[roll.sp] or 0) + 1
		end
		local bad = {}
		for spId, p in AlbumLogic.zoneOdds(biome) do
			local got = (hits[spId] or 0) / N
			local sigma = math.sqrt(p * (1 - p) / N)
			if math.abs(got - p) > 5 * sigma + 1e-4 then
				table.insert(bad, `{spId} {got} vs {p}`)
			end
		end
		for spId in hits do
			if AlbumLogic.zoneOdds(biome)[spId] == nil then
				table.insert(bad, `{spId} rolled but not shown`)
			end
		end
		t.expect(table.concat(bad, "; ")).toBe("")
	end)

	t.test("ALB-01 rounding: hundredths add up exactly, tiny chances read <0.01%", function()
		local h = AlbumLogic.hundredths({ 1, 1, 1 })
		t.expect(h[1] + h[2] + h[3]).toBe(10000)
		t.expect(h[1]).toBe(3334)
		t.expect(AlbumLogic.formatPct(3334)).toBe("33.34%")
		t.expect(AlbumLogic.formatPct(10000)).toBe("100.00%")
		t.expect(AlbumLogic.formatPct(5)).toBe("0.05%")
		t.expect(AlbumLogic.formatPct(0, true)).toBe("<0.01%")
		local tiny = AlbumLogic.hundredths({ 1, 1e-7 })
		t.expect(tiny[1]).toBe(10000)
		t.expect(tiny[2]).toBe(0)
		t.expect(#AlbumLogic.hundredths({})).toBe(0)
		t.expect(AlbumLogic.hundredths({ 0, 0 })[1]).toBe(0)
	end)

	-- AC5: research levels ------------------------------------------------------------------------------
	t.test("ALB-01-AC5 rev 81: a found species shows every line at once; variant chances at L4", function()
		local sp = zoneSpecies(Biomes.starter.id)[3]
		local saved = sp.conditions
		local weatherId = WeatherData.list[2].id
		sp.conditions = { time = "night", weather = { weatherId } } -- fixture (R25)
		local ok, err = pcall(function()
			local album = albumOf({ sp.id }, { [sp.id] = { "golden" } })
			local function entryAt(level: number): any
				local v = AlbumLogic.view(profile({ album = album, bestiaryLevel = level }))
				t.expect(v.level).toBe(level)
				return v.entries[sp.number]
			end
			-- the species' row of its zone's full table (every new block), within 0.01 % of its row in
			-- the folded AC1 table
			local odds = AlbumLogic.oddsView(sp.biome, album)
			local row
			for _, r in odds.tables[1].rows do
				if r.id == sp.id then
					row = r
				end
			end
			t.expect(row ~= nil).toBe(true)
			local full = AlbumLogic.chanceTable(sp.biome)[sp.id]
			t.expect(math.abs(full.h - row.h) <= 1).toBe(true)
			for level = 0, AlbumLogic.MAX_LEVEL do
				local e = entryAt(level)
				t.expect(e.name).toBe(sp.name)
				t.expect(e.rarity).toBe(sp.rarity)
				t.expect(e.owned).toBe(0)
				t.expect(table.concat(e.looks, ",")).toBe("normal,golden") -- frost/crystal not caught: "?"
				t.expect(e.dex).toBe(sp.dex) -- rev 42: the dex entry needs no research
				t.expect(e.desc).toBe(sp.feature)
				t.expect(e.zones[1].id).toBe(sp.biome)
				t.expect(e.zones[1].name).toBe(Biomes.get(sp.biome).name)
				t.expect(e.cond.time).toBe("night")
				t.expect(e.cond.weather[1]).toBe(weatherId)
				t.expect(type(e.abilities)).toBe("table") -- empty: "None known" until pet abilities exist
				t.expect(#e.chance).toBe(1)
				t.expect(e.chance[1].zone).toBe(sp.biome)
				t.expect(e.chance[1].name).toBe(Biomes.get(sp.biome).name)
				t.expect(e.chance[1].h).toBe(full.h)
				t.expect(e.chance[1].h > 0).toBe(true)
				t.expect(e.variants == nil).toBe(level < AlbumLogic.MAX_LEVEL)
			end
			-- L4: every look with its chance in LOOKS order; a look id only for the caught ones
			local e4 = entryAt(4)
			local ids, total = {}, 0
			for i, item in e4.variants do
				table.insert(ids, item.id or "?")
				total += item.h
				t.expect(item.h).toBe(AlbumLogic.variantChances()[i])
			end
			t.expect(table.concat(ids, ",")).toBe("normal,?,golden,?,?,?") -- rev 110 Starfall, rev 147 Radiant last
			t.expect(total).toBe(AlbumLogic.SCALE)
			-- a species without conditions reads "any time" (an empty condition table)
			sp.conditions = nil
			local plain = entryAt(0)
			t.expect(plain.cond.time == nil and plain.cond.weather == nil).toBe(true)
		end)
		sp.conditions = saved
		if not ok then
			error(err, 0)
		end
	end)

	-- Rev 42: the dex entries (owner: a short description for each pet) ----------------------------------
	t.test("ALB-01 rev 42 dex: every species has a short, unique, plain entry that names no other species", function()
		local problems: { string } = {}
		local seen: { [string]: string } = {}
		for _, sp in PetsConfig.list do
			local d = sp.dex
			if type(d) ~= "string" or d == "" then
				table.insert(problems, `{sp.id}: no dex entry`)
				continue
			end
			if #d > 120 then
				table.insert(problems, `{sp.id}: {#d} characters (at most 120)`)
			end
			if not string.match(d, "[%.!?]$") then
				table.insert(problems, `{sp.id}: does not end with . ! or ?`)
			end
			-- glyph lint: printable ASCII only (no middle dot, no emoji, no symbols)
			if string.find(d, "[^\32-\126]") then
				table.insert(problems, `{sp.id}: a character outside printable ASCII`)
			end
			if seen[d] then
				table.insert(problems, `{sp.id}: same entry as {seen[d]}`)
			end
			seen[d] = sp.id
			local low = string.lower(d)
			if string.find(low, string.lower(sp.feature), 1, true) then
				table.insert(problems, `{sp.id}: repeats its feature line`)
			end
			for _, other in PetsConfig.list do
				if other.id ~= sp.id and string.find(low, string.lower(other.name), 1, true) then
					table.insert(problems, `{sp.id}: names another species ({other.name})`)
				end
			end
		end
		t.expect(#PetsConfig.list).toBe(AlbumLogic.TOTAL)
		-- the lint itself catches a middle dot and an emoji
		t.expect(string.find("a \u{00B7} b", "[^\32-\126]") ~= nil).toBe(true)
		t.expect(string.find("ok \u{1F525}", "[^\32-\126]") ~= nil).toBe(true)
		if #problems > 0 then
			error(table.concat(problems, "\n"))
		end
	end)

	t.test("BST-00-AC7 Scar origins appear only below discovered entries at every research level", function()
		local expected = {
			giltbun = true,
			glintfox = true,
			prismquill = true,
			gildhorn_stag = true,
			lumenbark_bear = true,
			gilded_slime = true,
			shardling = true,
			shieldhorn = true,
		} :: { [string]: boolean }
		local seen: { [string]: boolean } = {}
		local count = 0
		for _, sp in PetsConfig.list do
			local text = sp.lore
			t.expect(text ~= nil).toBe(expected[sp.id] == true)
			if not text then
				continue
			end
			count += 1
			t.expect(sp.biome).toBe("sanctum")
			t.expect(#text <= 120 and not string.find(text, "[^\32-\126]")).toBe(true)
			t.expect(string.match(text, "[%.!?]$") ~= nil).toBe(true)
			t.expect(text ~= sp.dex and text ~= sp.feature and not seen[text]).toBe(true)
			seen[text] = true
			local low = string.lower(text)
			t.expect(string.find(low, "was an ordinary birch backwater ", 1, true)).toBe(1)
			t.expect(string.find(low, "the scar's light turned it", 1, true) ~= nil).toBe(true)
			for _, word in { "infect", "sick", "disease", "virus", "plague", "rot", "crack", "corrupt", "taint" } do
				t.expect(string.find(low, word, 1, true) == nil).toBe(true)
			end
			for _, other in PetsConfig.list do
				t.expect(string.find(low, string.lower(other.name), 1, true) == nil).toBe(true)
			end
			local found = albumOf({ sp.id })
			for level = 0, AlbumLogic.MAX_LEVEL do
				t.expect(AlbumLogic.entry({}, sp.number, level).lore).toBe(nil)
				t.expect(AlbumLogic.entry(found, sp.number, level).lore).toBe(text)
			end
		end
		t.expect(count).toBe(8)
		t.expect(PetsConfig.byId.shardling.dex)
			.toBe("Skitters around the crater rim, chiming whenever it bumps into a stone, then sits very still to listen.")
	end)

	-- AC6 (unit): research is an Upgrades track -------------------------------------------------------
	t.test("ALB-01-AC6 research is the Upgrades track 'bestiary': prices, refusals, card texts", function()
		local prices = EconomyData.bestiary.research
		t.expect(#prices).toBe(4)
		t.expect(table.find(UpgradeLogic.KINDS, "bestiary") ~= nil).toBe(true)
		local track = UpgradeLogic.TRACKS.bestiary
		t.expect(track.field).toBe("bestiaryLevel")
		t.expect(`{track.min}-{track.max}`).toBe("0-4")
		t.expect(track.max).toBe(AlbumLogic.MAX_LEVEL)
		t.expect(track.sink).toBe("Bestiary")
		for level = 0, 3 do
			t.expect(UpgradeLogic.price("bestiary", level)).toBe(prices[level + 1])
			t.expect(UpgradeLogic.sku("bestiary", level + 1)).toBe(`L{level + 1}`)
		end
		t.expect(UpgradeLogic.price("bestiary", 4)).toBe(nil)
		local function at(level: any, coins: any): { [string]: any }
			return { coins = coins, bestiaryLevel = level }
		end
		local ok, why, price, nextLevel = UpgradeLogic.check(at(3, prices[4] - 1), "bestiary", 4)
		t.expect(`{ok}:{why}:{price}`).toBe(`false:not enough coins:{prices[4]}`)
		ok, why, price, nextLevel = UpgradeLogic.check(at(3, prices[4]), "bestiary", 4)
		t.expect(`{ok}:{why}:{price}:{nextLevel}`).toBe(`true:nil:{prices[4]}:4`)
		t.expect(select(2, UpgradeLogic.check(at(4, 1e15), "bestiary", 5))).toBe("max level")
		t.expect(select(2, UpgradeLogic.check(at(4, 1e15), "bestiary"))).toBe("max level")
		t.expect(select(2, UpgradeLogic.check(at(1, 1e15), "bestiary", 1))).toBe("stale") -- a double tap
		t.expect(select(2, UpgradeLogic.check(at(0, 1e15), "bestiary", 0 / 0))).toBe("stale")
		t.expect(select(2, UpgradeLogic.check(at(0, 0 / 0), "bestiary", 1))).toBe("not enough coins")
		-- apply moves the level only (the Coins are spent by Systems/Wallet)
		local p = at(2, 7)
		t.expect(UpgradeLogic.apply(p, "bestiary")).toBe(3)
		t.expect(`{p.bestiaryLevel}:{p.coins}`).toBe("3:7")
		-- the card: research's Heat bonus a -> b (rev 90; the level shows on the card's level chip), what
		-- the next level reveals, "(max)" at 4
		local c0 = UpgradeLogic.card(at(0, prices[1]), "bestiary", nil)
		t.expect(c0.title).toBe("Bestiary Research")
		t.expect(c0.line).toBe("Heat +0% -> +5%")
		t.expect(c0.note).toBe("Unfound pets: shape and zone") -- rev 81
		t.expect(c0.price).toBe(prices[1])
		t.expect(c0.affordable).toBe(true)
		local c3 = UpgradeLogic.card(at(3, 0), "bestiary", nil)
		t.expect(c3.note).toBe("Abilities and variant chances")
		t.expect(c3.affordable).toBe(false)
		local c4 = UpgradeLogic.card(at(4, 1e15), "bestiary", nil)
		t.expect(c4.line).toBe("Heat +20% (max)")
		t.expect(c4.maxed).toBe(true)
		t.expect(c4.price).toBe(nil)
		-- a saved level out of range reads the same in both modules
		for _, bad in { 9, -2, 0 / 0, 1.5 } do
			local a, b =
				AlbumLogic.level({ bestiaryLevel = bad }), UpgradeLogic.level({ bestiaryLevel = bad }, "bestiary")
			t.expect(`{bad}:{a}`).toBe(`{bad}:{b}`)
		end
		t.expect(AlbumLogic.level({ bestiaryLevel = 9 })).toBe(4)
		t.expect(AlbumLogic.level({ bestiaryLevel = -2 })).toBe(0)
		t.expect(AlbumLogic.level({})).toBe(0)
		-- owner 2026-12-04: a Bestiary entry shows no "Research level N in Upgrades reveals ..." hints;
		-- locked lines are simply absent (the Upgrades row says what the next level reveals)
		t.expect((UiText.bestiary :: any).hint).toBe(nil)
		t.expect((UiText.bestiary :: any).reveals).toBe(nil)
	end)

	t.test("ALB-01-AC6 no Bestiary remote buys or acts: GetBestiary is a view with no arguments", function()
		local okNet, Net = pcall(require, Shared:FindFirstChild("Net") :: any)
		if not okNet then
			t.skip("Net needs RunService (engine or the extended offline runner)")
		end
		local names: { [string]: boolean } = {}
		for _, list in { Net.EVENTS, Net.UNRELIABLE, Net.FUNCTIONS } do
			for _, name in list do
				names[name] = true
			end
		end
		t.expect(names.BestiaryResearch == nil and names.AlbumAction == nil).toBe(true)
		t.expect(names.GetBestiary).toBe(true)
		t.expect(names.BuyUpgrade).toBe(true) -- the one purchase path (UPG-01, now with "bestiary")
		local bestiaryRemotes = {}
		for name in names do
			local lower = string.lower(name)
			if string.find(lower, "bestiary", 1, true) or string.find(lower, "album", 1, true) then
				table.insert(bestiaryRemotes, name)
			end
		end
		t.expect(table.concat(bestiaryRemotes, ",")).toBe("GetBestiary")
		-- GetBestiary takes no argument (Validate refuses extras before Systems/Album)
		local sss = service("ServerScriptService")
		local Server = sss and sss:FindFirstChild("Server")
		local NetDir = Server and Server:FindFirstChild("Net")
		if NetDir then
			local Validate = require((NetDir :: any).Validate) :: any
			t.expect((Validate.args({}))).toBe(true)
			t.expect((Validate.args({}, "odds"))).toBe(false)
			t.expect((Validate.args({}, nil, "birch"))).toBe(false)
		end
	end)

	-- Milestones -------------------------------------------------------------------------------------
	t.test("ALB-01 milestones: 5/10/15 per zone add +1/+2/+7 %, the 10 pays Coins (rev 151: no Ember)", function()
		local birch = zoneSpecies(Biomes.starter.id)
		local ids = {}
		for i = 1, 10 do
			table.insert(ids, birch[i].id)
		end
		local p = profile({ album = albumOf(ids) })
		local due = AlbumLogic.due(p)
		local dueIds = {}
		for _, m in due do
			table.insert(dueIds, m.id)
		end
		t.expect(table.concat(dueIds, ",")).toBe(`zone5:{Biomes.starter.id},zone10:{Biomes.starter.id}`)
		local claimed = {}
		for _, m in due do
			claimed[m.id] = true
			t.expect(`{m.id} rush {m.rush}`).toBe(`{m.id} rush 0`)
			t.expect((m :: any).embers).toBe(nil)
		end
		t.expect(close(AlbumLogic.incomeBonus(claimed), 0.03)).toBe(true)
		local full = table.clone(claimed)
		full[`zone15:{Biomes.starter.id}`] = true
		t.expect(close(AlbumLogic.incomeBonus(full), 0.10)).toBe(true)
		local ten = AlbumLogic.byMilestone[`zone10:{Biomes.starter.id}`]
		t.expect(AlbumLogic.milestoneCoins(ten, 0)).toBe(EconomyData.bestiary.milestoneMinBase * 1)
		t.expect(AlbumLogic.milestoneCoins(ten, 10)).toBe(10 * EconomyData.bestiary.milestoneIncomeSeconds)
		t.expect(AlbumLogic.milestoneCoins(AlbumLogic.byMilestone[`zone5:{Biomes.starter.id}`], 10)).toBe(0)
		-- claimed milestones are not due again; rev 151: freed pets reach no milestone any more
		p.milestones = claimed
		p.stats = { freed = 10000 }
		t.expect(#AlbumLogic.due(p)).toBe(0)
		-- unknown or false entries add no bonus, nor do the saved claims of the retired ones (rev 151)
		t.expect(AlbumLogic.incomeBonus({ bogus = true, [`zone15:{Biomes.starter.id}`] = false })).toBe(0)
		t.expect(AlbumLogic.incomeBonus({ found30 = true, found120 = true, freed100 = true })).toBe(0)
		t.expect(AlbumLogic.byMilestone.found30 == nil and AlbumLogic.byMilestone.freed100 == nil).toBe(true)
	end)

	-- G2 judge 2026-12-10: no Bestiary header capture showed the next milestone (§4 header: "the bar, the
	-- bonus and the next milestone"); the L0 entry showed a hint line.
	t.test("ALB-01-AC8 header: the next milestone, the nearest still ahead and reachable", function()
		local start = Biomes.starter
		local birch = zoneSpecies(start.id)
		local p = profile({ album = albumOf({ birch[1].id, birch[2].id }) })
		local m = AlbumLogic.nextMilestone(AlbumLogic.view(p).milestones)
		t.expect(m and m.id).toBe(`zone5:{start.id}`)
		t.expect(AlbumLogic.nextLine(m)).toBe(`Next: {start.name} 2 / 5, +1% income`)
		-- the 5 claimed and 7 found: Birch's 10 (3 to go) beats every other zone's 5
		local ids = {}
		for i = 1, 7 do
			table.insert(ids, birch[i].id)
		end
		p = profile({ album = albumOf(ids) })
		p.milestones = { [`zone5:{start.id}`] = true }
		m = AlbumLogic.nextMilestone(AlbumLogic.view(p).milestones)
		t.expect(m and m.id).toBe(`zone10:{start.id}`)
		t.expect(AlbumLogic.nextLine(m)).toBe(`Next: {start.name} 7 / 10, +2% income`)
		-- a tie keeps the list order (zone order): with nothing found, the starter zone's 5 comes first
		m = AlbumLogic.nextMilestone(AlbumLogic.view(profile({ album = {} })).milestones)
		t.expect(m and m.id).toBe(`zone5:{start.id}`)
		-- every zone milestone claimed: the found-in-all Income Rush
		local all: { [string]: boolean } = {}
		for _, ms in AlbumLogic.MILESTONES do
			if ms.kind == "zone" then
				all[ms.id] = true
			end
		end
		p = profile({ album = albumOf(ids) })
		p.milestones = all
		m = AlbumLogic.nextMilestone(AlbumLogic.view(p).milestones)
		t.expect(m and m.id).toBe("found140")
		t.expect(AlbumLogic.nextLine(m)).toBe("Next: 7 / 140 found, Income x2 for 15 min")
		-- all claimed: no line
		all.found140 = true
		m = AlbumLogic.nextMilestone(AlbumLogic.view(p).milestones)
		t.expect(m).toBe(nil)
		t.expect(AlbumLogic.nextLine(m)).toBe("")
		-- a zone milestone past the zone's species is never offered; reached but unclaimed ones are skipped
		local list = {
			{ id = "x", kind = "zone", biome = start.id, at = AlbumLogic.zoneTotals()[start.id] + 1, have = 0 },
			{ id = "y", kind = "zone", biome = start.id, at = 5, have = 5 },
			{ id = "z", kind = "found", at = 140, have = 20 },
		}
		t.expect((AlbumLogic.nextMilestone(list) :: any).id).toBe("z")
		t.expect(AlbumLogic.nextMilestone(nil)).toBe(nil)
		-- every zone holds enough species for its 15 (else that milestone could never be the next)
		for _, b in Biomes.list do
			t.expect(`{b.id} {(AlbumLogic.zoneTotals()[b.id] or 0) >= 15}`).toBe(`{b.id} true`)
		end
	end)

	t.test("ALB-01-AC5 L0: number only, no hint text (rev 42; G2 judge 2026-12-10)", function()
		-- the hint line the L0 entry showed is gone from the texts; no Bestiary text tells how to find a pet
		t.expect(UiText.bestiary.notFound).toBe(nil)
		for key, text in UiText.bestiary do
			if type(text) == "string" then
				local low = string.lower(text)
				local hint = string.find(low, "discover", 1, true) ~= nil
					or string.find(low, "thaw blocks", 1, true) ~= nil
					or string.find(low, "not found", 1, true) ~= nil
				t.expect(`{key} hint {hint}`).toBe(`{key} hint false`)
			end
		end
		-- the view of an unfound species at L0 carries its number and nothing else to draw
		local n = (PetsConfig.byId[zoneSpecies(Biomes.starter.id)[1].id] :: any).number
		local e = AlbumLogic.view(profile({ album = {} })).entries[n]
		local keys = {}
		for k in e do
			table.insert(keys, k)
		end
		table.sort(keys)
		t.expect(table.concat(keys, ",")).toBe("n")
	end)

	t.test("BST-00-AC6 rev 151 found in all: only 140, an Income Rush of 15 min, claimed once", function()
		-- rev 148 (owner default 2026-12-08): the 140-found milestone with the 152-species catalogue; rev
		-- 151 (owner: Embers removed): its Ember became an Income Rush, the Ember-only 30/60/90/120 went
		local ats = {}
		for _, m in AlbumLogic.MILESTONES do
			if m.kind ~= "zone" then
				table.insert(ats, `{m.id}:{m.kind}:{m.at}:{m.rush}:{m.coins}:{m.bonus}`)
			end
		end
		t.expect(table.concat(ats, ",")).toBe("found140:found:140:15:false:0")
		local ids = {}
		for n = 1, 140 do
			table.insert(ids, PetsConfig.NUMBERED[n])
		end
		local p = profile({ album = albumOf(ids) })
		local claimed: { [string]: boolean } = {}
		for _, m in AlbumLogic.due(p) do
			claimed[m.id] = true
		end
		t.expect(claimed.found140).toBe(true)
		t.expect(claimed.found120).toBe(nil)
		-- 139 found: not due yet; claimed: never due again
		local short = profile({ album = albumOf({ table.unpack(ids, 1, 139) }) })
		for _, m in AlbumLogic.due(short) do
			t.expect(m.id ~= "found140").toBe(true)
		end
		p.milestones = claimed
		for _, m in AlbumLogic.due(p) do
			t.expect(m.id ~= "found140").toBe(true)
		end
	end)

	t.test("BST-00-AC4 the when-line of an area species (rev 151: no Ember pool)", function()
		-- the Bestiary's when-line and chance-line words (R25; rev 147 R46 names the part)
		t.expect(AlbumLogic.whenText({ area = "inner" })).toBe("Heartwood only")
		t.expect(AlbumLogic.whenText({ time = "night" })).toBe(UiText.bestiary.nightOnly)
		t.expect(AlbumLogic.whenText({})).toBe(UiText.bestiary.anyTime)
		t.expect(AlbumLogic.chanceWhen({ area = "inner" })).toBe("in the Heartwood")
		t.expect(AlbumLogic.chanceWhen({ time = "night" })).toBe(UiText.bestiary.chanceWhen.night)
		-- a found inner species' entry carries its area in `cond`
		local e = AlbumLogic.entry(albumOf({ "gildhorn_stag" }), PetsConfig.byId.gildhorn_stag.number, 0)
		t.expect(e.cond and e.cond.area).toBe("inner")
		t.expect(AlbumLogic.whenText(e.cond)).toBe("Heartwood only")
	end)

	t.test("rev 151 no Embers: the view and milestones carry none; retired saved counts are ignored", function()
		local birch = Biomes.starter.id
		local second = Biomes.list[2].id
		-- the Ember rules are gone from the shared logic
		for _, name in { "emberPool", "emberPick", "emberFor", "emberCount", "freeCompleted" } do
			t.expect(`{name} {(AlbumLogic :: any)[name] == nil}`).toBe(`{name} true`)
		end
		-- a saved profile that still holds Ember counts: the view shows none of them and nothing breaks
		local v = AlbumLogic.view(
			profile({ zones = { [birch] = true, [second] = true }, emberZones = { [second] = 1 }, embers = 2 })
		)
		t.expect(v.embers == nil and v.emberWaiting == nil and v.emberFree == nil).toBe(true)
		for _, m in v.milestones do
			t.expect(m.embers).toBe(nil)
			t.expect(type(m.rush)).toBe("number")
		end
		t.expect(v.nextPrice == nil and v.oddsOpen == nil).toBe(true)
		-- bad saved numbers are harmless too
		local bad = AlbumLogic.view(profile({ embers = 0 / 0, emberZones = { [birch] = -1 } }))
		t.expect(bad.found).toBe(0)
	end)

	-- Engine -------------------------------------------------------------------------------------------
	local function engine(): (Player?, any)
		local RunService = service("RunService")
		local p = QaTarget.player()
		if not RunService or not RunService:IsRunning() or not p then
			return nil, nil
		end
		local Server = service("ServerScriptService"):WaitForChild("Server")
		return p,
			{
				Album = require(Server.Systems.Album) :: any,
				Heat = require(Server.Systems.Heat) :: any,
				Pets = require(Server.Systems.Pets) :: any,
				Ice = require(Server.Systems.Ice) :: any,
				Wallet = require(Server.Systems.Wallet) :: any,
				Upgrades = require(Server.Systems.Upgrades) :: any,
				Rewards = require(Server.Systems.Rewards) :: any,
				Zones = require(Server.Systems.Zones) :: any,
				PlayerData = require(Server.Data.PlayerData) :: any,
				Analytics = require(Server.Analytics) :: any,
			}
	end

	-- saves the Bestiary fields of a profile and returns a restore function
	local function keep(prof: any): () -> ()
		local album: { [string]: any } = {}
		for id, e in prof.album do
			local entry = e :: any
			album[id] = { d = entry.d, v = if type(entry.v) == "table" then table.clone(entry.v) else entry.v }
		end
		local saved = {
			album = album,
			milestones = table.clone(prof.milestones),
			embers = prof.embers,
			emberZones = table.clone(prof.emberZones),
			level = prof.bestiaryLevel,
			coins = prof.coins,
			freed = prof.stats.freed,
			incomeUntil = prof.boosts.incomeUntil,
			earnedItems = prof.earnedItems,
			earnedStats = prof.earnedStats,
		}
		return function()
			prof.album = saved.album
			prof.milestones = saved.milestones
			prof.embers = saved.embers
			prof.emberZones = saved.emberZones
			prof.bestiaryLevel = saved.level
			prof.coins = saved.coins
			prof.stats.freed = saved.freed
			prof.boosts.incomeUntil = saved.incomeUntil
			prof.earnedItems = saved.earnedItems
			prof.earnedStats = saved.earnedStats
		end
	end

	t.test("ALB-01-AC2 engine: a pet traded away stays discovered with 0 owned", function()
		local p, S = engine()
		if not p then
			t.skip("needs Play with a player")
		end
		local player = p :: Player
		local prof = S.PlayerData.get(player)
		t.expect(prof ~= nil).toBe(true)
		local restore = keep(prof)
		S.PlayerData.markQA(player)
		local ok, err = pcall(function()
			local sp = zoneSpecies(Biomes.starter.id)[4]
			prof.album[sp.id] = nil
			local record = S.Pets.grant(player, { sp = sp.id, sz = 1, va = "normal", rarity = sp.rarity }, "qa")
			t.expect(record ~= nil).toBe(true)
			local before = S.Album.view(player).entries[sp.number]
			t.expect(before.id).toBe(sp.id)
			t.expect(before.owned >= 1).toBe(true)
			S.Pets.remove(player, record.id) -- as a trade does
			task.wait()
			local after = S.Album.view(player).entries[sp.number]
			t.expect(after.id).toBe(sp.id)
			t.expect(after.name).toBe(sp.name)
			t.expect(after.owned).toBe(before.owned - 1)
			t.expect(AlbumLogic.isDiscovered(prof.album, sp.id)).toBe(true)
		end)
		task.wait()
		restore()
		if not ok then
			error(err, 0)
		end
	end)

	t.test("ALB-01-AC3 engine: the 10th Birch species pays its milestone; rev 151: no Ember, no Ember block", function()
		local p, S = engine()
		if not p then
			t.skip("needs Play with a player")
		end
		local player = p :: Player
		local prof = S.PlayerData.get(player)
		local restore = keep(prof)
		S.PlayerData.markQA(player)
		local biome = Biomes.starter.id
		local ok, err = pcall(function()
			local birch = zoneSpecies(biome)
			for _, sp in birch do
				prof.album[sp.id] = nil
			end
			for id in prof.milestones do
				if string.find(id, `:{biome}`, 1, true) then
					prof.milestones[id] = nil
				end
			end
			prof.emberZones = {}
			prof.embers = 0
			-- the found-in-all milestones count as claimed so only Birch's pay during the test
			for id, m in AlbumLogic.byMilestone do
				if m.kind ~= "zone" then
					prof.milestones[id] = true
				end
			end
			for i = 1, 9 do
				S.Pets.discover(prof, { sp = birch[i].id, sz = 1, va = "normal" })
			end
			S.Album.check(player) -- the 5 milestone
			local bonus9 = S.Album.bonus(player)
			local coins9 = prof.coins
			S.Pets.discover(prof, { sp = birch[10].id, sz = 1, va = "normal" })
			local claimed = S.Album.check(player)
			t.expect(table.find(claimed, `zone10:{biome}`) ~= nil).toBe(true)
			t.expect(close(S.Album.bonus(player) - bonus9, 0.02)).toBe(true)
			t.expect(prof.coins > coins9).toBe(true)
			-- rev 151: no Ember is granted and nothing spawns one
			t.expect(next(prof.emberZones)).toBe(nil)
			t.expect(prof.embers).toBe(0)
			t.expect(S.Album.enterZone).toBe(nil)
			t.expect(S.Ice.spawnEmber).toBe(nil)
		end)
		restore()
		S.Album.check(player) -- re-applies the real milestones' income bonus state
		if not ok then
			error(err, 0)
		end
	end)

	t.test("rev 151 engine: the 140-found milestone grants a 15 min Income Rush once", function()
		local p, S = engine()
		if not p then
			t.skip("needs Play with a player")
		end
		local player = p :: Player
		local prof = S.PlayerData.get(player)
		local restore = keep(prof)
		S.PlayerData.markQA(player)
		local ok, err = pcall(function()
			-- 140 species found straight in the album (no grant hooks), every other milestone claimed
			for n = 1, 140 do
				prof.album[PetsConfig.NUMBERED[n]] = { d = true, v = { normal = true } }
			end
			for id in AlbumLogic.byMilestone do
				prof.milestones[id] = id ~= "found140"
			end
			prof.boosts.incomeUntil = 0
			prof.earnedItems = {}
			prof.earnedStats = {}
			t.expect(#S.Album.check(player)).toBe(0)
			t.expect(prof.milestones.found140 == true).toBe(false)
			prof.earnedStats = { got = {}, used = {}, admin = {}, removed = {} }
			local claimed = S.Album.check(player)
			t.expect(table.concat(claimed, ",")).toBe("found140")
			local minutes = AlbumLogic.byMilestone.found140.rush
			t.expect(minutes).toBe(15)
			t.expect(prof.boosts.incomeUntil).toBe(0)
			t.expect(prof.earnedItems.incomeRush15).toBe(1)
			-- claimed: never again
			local until1 = prof.boosts.incomeUntil
			t.expect(#S.Album.check(player)).toBe(0)
			t.expect(prof.boosts.incomeUntil).toBe(until1)
			t.expect(prof.earnedStats.got.incomeRush15).toBe(1)
		end)
		restore()
		S.Album.check(player)
		if not ok then
			error(err, 0)
		end
	end)

	t.test("ALB-01-AC6 engine: research bought in Upgrades spends once through the Bestiary sink", function()
		local p, S = engine()
		if not p then
			t.skip("needs Play with a player")
		end
		local player = p :: Player
		local prof = S.PlayerData.get(player)
		local restore = keep(prof)
		S.PlayerData.markQA(player)
		local calls = {}
		S.Analytics.setBackend({
			onboarding = function() end,
			economy = function(_player, flow, _currency, amount, _balance, transactionType, sku)
				table.insert(calls, { flow = flow, amount = amount, type = transactionType, sku = sku })
			end,
			custom = function() end,
		})
		local ok, err = pcall(function()
			local price = EconomyData.bestiary.research[4]
			prof.bestiaryLevel = 3
			S.Wallet.setForQA(player, price - 1)
			local okA, whyA = S.Upgrades.buy(player, "bestiary", 4)
			t.expect(`{okA}:{whyA}`).toBe("false:not enough coins")
			t.expect(prof.coins).toBe(price - 1)
			t.expect(prof.bestiaryLevel).toBe(3)
			S.Wallet.setForQA(player, price + 5)
			t.expect(select(2, S.Upgrades.buy(player, "bestiary", 3))).toBe("stale")
			t.expect((S.Upgrades.buy(player, "bestiary", 4))).toBe(true)
			t.expect(prof.coins).toBe(5)
			t.expect(prof.bestiaryLevel).toBe(4)
			t.expect(select(2, S.Upgrades.buy(player, "bestiary", 4))).toBe("stale") -- a double tap
			t.expect(select(2, S.Upgrades.buy(player, "bestiary", 5))).toBe("max level")
			t.expect(prof.coins).toBe(5)
			local sinks = {}
			for _, c in calls do
				if c.flow == "sink" then
					table.insert(sinks, `{c.type}/{c.sku}/{c.amount}`)
				end
			end
			t.expect(table.concat(sinks, ",")).toBe(`Bestiary/L4/{price}`)
			-- the Bestiary reads the level (rev 81, GAME_SPEC §4 Bestiary: a found species shows its chance
			-- at every level, an unfound one from L3; QA fixes 2026-12-05: this check still expected rev
			-- 80's found species hidden at L3)
			local list = zoneSpecies(Biomes.starter.id)
			local sp, other = list[1], list[2]
			S.Pets.discover(prof, { sp = sp.id, sz = 1, va = "normal" })
			prof.album[other.id] = nil -- unfound here (restore() puts the album back)
			for _, level in { 4, 3, 0 } do
				prof.bestiaryLevel = level
				t.expect(type(S.Album.view(player).entries[sp.number].chance)).toBe("table")
			end
			prof.bestiaryLevel = 2
			t.expect(S.Album.view(player).entries[other.number].chance).toBe(nil)
			prof.bestiaryLevel = 3
			t.expect(type(S.Album.view(player).entries[other.number].chance)).toBe("table")
		end)
		S.Analytics.setBackend(nil)
		restore()
		if not ok then
			error(err, 0)
		end
	end)
end
