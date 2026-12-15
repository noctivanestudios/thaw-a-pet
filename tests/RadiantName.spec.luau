--!strict
-- SCAR-01 (GAME_SPEC rev 147, R34, §3; owner 2026-12-08: "Sanctuary of the first thaw не підходе",
-- the owner chose Radiant Scar): zone 8 shows as the Radiant Scar in every player-facing text, while
-- every id stays (rename map: docs/notes/RADIANT-SCAR-147.md §2).
-- * AC1: the zone's name, the title sunkeeper's display name (Starkeeper), the sanctum achievements'
--   names and how-to lines and the pet lore that names the zone read as the map; a scan of every
--   player-facing string table (UiText, Config/Biomes, Config/Titles, Config/Achievements through
--   AchievementLogic.how, Config/Pets, Config/Style, the secret catalogue) finds no "Sanctuary" and no
--   "Sun Gate". The "First Thaw" stamp and title are not the zone and stay.
-- * AC2: the biome id sanctum, every sanctum.* achievement id, the title id sunkeeper and the SunRay tag
--   are unchanged, and a saved profile that holds them loads with no repair.
-- Pure: offline in Lune (`lune run tools/sim/run_specs.luau RadiantName.spec`).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local AlbumLogic = require(Shared.Logic.AlbumLogic) :: any
local Biomes = require(Shared.Config.Biomes) :: any
local Titles = require(Shared.Config.Titles) :: any
local Achievements = require(Shared.Config.Achievements) :: any
local AchievementLogic = require(Shared.Logic.AchievementLogic) :: any
local SunGateLogic = require(Shared.Logic.SunGateLogic) :: any
local PetsConfig = require(Shared.Config.Pets) :: any
local Style = require(Shared.Config.Style) :: any
local UiText = require(Shared.Config.UiText) :: any
local Server = game:GetService("ServerScriptService"):WaitForChild("Server")
local Migrate = require(Server:WaitForChild("Data"):WaitForChild("Migrate")) :: any
local Template = require(Server:WaitForChild("Data"):WaitForChild("Template")) :: any
local Secrets = require(Server:WaitForChild("Secrets"):WaitForChild("Catalogue")) :: any

-- The rename map (docs/notes/RADIANT-SCAR-147.md §2): achievement id -> { name, how-to }.
local SANCTUM_ROWS: { [string]: { string } } = {
	["sanctum.rite"] = { "Rite of Thaw", "Thaw a rite block" },
	["sanctum.legendary"] = { "Radiant Treasure", "Catch a Legendary or better pet in the Radiant Scar" },
	["sanctum.sparkS"] = { "Pure Spark", "Catch a pet with Spark S or better" },
	["sanctum.large5"] = { "Crater Five", "Thaw 5 Large blocks in the Radiant Scar" },
	["sanctum.catch80"] = { "Scar Regular", "Catch 80 pets in the Radiant Scar" },
	["sanctum.ray"] = { "First Shard", "Light a star shard" },
	["sanctum.rite5"] = { "Rite Keeper", "Thaw 5 rite blocks" },
	["sanctum.core"] = { "Heart of the Star", "Thaw a Core block in the Radiant Scar" },
	["sanctum.found12"] = { "Scar Naturalist", "Find 12 Radiant Scar species" },
}
-- the zone's species whose lore named it (map row Config/Pets): species id -> hint
local LORE: { [string]: string } = {
	jade_carp = "Circles the Scar's pond",
	star_koi_dragon = "Leaps the Scar's waterfall",
	templeback = "Carried the first shrine on its back",
	lanternwhale = "Lights the Scar's sky once a season",
}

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

-- Every string value under `v` (cycles skipped), with its path.
local function strings(v: any, path: string, out: { { string } }, seen: { [any]: boolean })
	if type(v) == "string" then
		table.insert(out, { path, v })
	elseif type(v) == "table" and not seen[v] then
		seen[v] = true
		for k, x in v do
			strings(x, `{path}.{tostring(k)}`, out, seen)
		end
	end
end

-- The player-facing strings of the tables AC1 names (text fields only: ids are not shown).
local function playerTexts(): { { string } }
	local out: { { string } } = {}
	strings(UiText, "UiText", out, {})
	for _, b in Biomes.list do
		table.insert(out, { `Biomes.{b.id}.name`, b.name })
		table.insert(out, { `Biomes.{b.id}.family`, b.family })
	end
	for _, title in Titles.list do
		table.insert(out, { `Titles.{title.id}.name`, title.name })
		table.insert(out, { `Titles.{title.id}.how`, UiText.titleHow[title.id] })
	end
	for _, a in Achievements.list do
		table.insert(out, { `Achievements.{a.id}.name`, UiText.achievements.names[a.id] })
		for tier = 1, #a.tiers do
			table.insert(out, { `Achievements.{a.id}[{tier}].how`, AchievementLogic.how(a, tier) })
		end
	end
	for _, sp in PetsConfig.list do
		for _, field in { "name", "feature", "hint", "dex" } do
			table.insert(out, { `Pets.{sp.id}.{field}`, sp[field] })
		end
	end
	for _, look in Style.looks do
		table.insert(out, { `Style.looks.{look.id}.name`, look.name })
	end
	for _, item in Style.items do
		table.insert(out, { `Style.items.{item.id}.name`, item.name })
	end
	for _, s in Secrets.list do
		table.insert(out, { `Secrets.{s.id}.name`, s.name })
	end
	return out
end

-- the load path of Data/PlayerData: supported, migrate and sanitise a copy
local function load(data: any): (any, { string })
	assert(Migrate.supported(data))
	local copy = deepCopy(data)
	Migrate.run(copy)
	return copy, Migrate.sanitize(copy)
end

return function(t: any)
	t.test(
		"SCAR-01-AC1 zone 8 reads Radiant Scar; Starkeeper; the sanctum achievements and lore follow the map",
		function()
			t.expect(Biomes.byId.sanctum.name).toBe("Radiant Scar")
			t.expect(Biomes.list[8].name).toBe("Radiant Scar")
			t.expect(UiText.titleName.sunkeeper).toBe("Starkeeper")
			t.expect(Titles.byId.sunkeeper.name).toBe("Starkeeper")
			-- the sanctum rows, in zone order, exactly as the map (and nothing else in the zone)
			local rows = Achievements.byZone.sanctum
			t.expect(#rows).toBe(9)
			for _, a in rows do
				local want = SANCTUM_ROWS[a.id]
				t.expect(`{a.id} mapped:{want ~= nil}`).toBe(`{a.id} mapped:true`)
				if want then
					t.expect(`{a.id} name:{UiText.achievements.names[a.id]}`).toBe(`{a.id} name:{want[1]}`)
					t.expect(`{a.id} how:{AchievementLogic.how(a, 1)}`).toBe(`{a.id} how:{want[2]}`)
				end
			end
			for id, hint in LORE do
				local sp = PetsConfig.byId[id]
				t.expect(`{id}:{sp and sp.biome}:{sp and sp.hint}`).toBe(`{id}:sanctum:{hint}`)
			end
		end
	)

	t.test("SCAR-01-AC1 no player-facing string names the Sanctuary or the Sun Gate", function()
		local texts = playerTexts()
		t.expect(#texts > 1000).toBe(true) -- the scan reached every table
		local bad = {}
		for _, entry in texts do
			local path, text = entry[1], entry[2]
			t.expect(`{path} is text:{type(text)}`).toBe(`{path} is text:string`)
			local low = string.lower(text)
			if string.find(low, "sanctuar", 1, true) or string.find(low, "sun gate", 1, true) then
				table.insert(bad, `{path} = "{text}"`)
			end
		end
		t.expect(table.concat(bad, "; ")).toBe("")
		-- the First Thaw stamp and title are not the zone: they stay
		t.expect(UiText.titleName.firstThaw).toBe("First Thaw")
	end)

	t.test(
		"SCAR-01-AC2 every id stays: sanctum, sanctum.*, sunkeeper, SunRay; a saved profile loads with no repair",
		function()
			t.expect(Biomes.list[8].id).toBe("sanctum")
			t.expect(Biomes.byId.sanctum.index).toBe(8)
			for id in SANCTUM_ROWS do
				t.expect(`{id}:{Achievements.byId[id] ~= nil and Achievements.byId[id].zone}`).toBe(`{id}:sanctum`)
			end
			t.expect(Titles.byId.sunkeeper.rule.kind).toBe("biomes")
			t.expect(Titles.byId.sunkeeper.rule.count).toBe(SunGateLogic.RAYS)
			t.expect(SunGateLogic.TAG).toBe("SunRay")
			-- a profile saved before the rename: the zone, its achievements, a (retired, rev 151) Ember count, its
			-- species found and the title worn
			local saved = deepCopy(Template)
			saved.version = Migrate.CURRENT
			for _, b in Biomes.list do
				saved.zones[b.id] = true
			end
			for id in SANCTUM_ROWS do
				saved.achievements.done[id] = 1
			end
			saved.achievements.counts = {}
			saved.emberZones = { sanctum = 1 }
			saved.embers = 2
			saved.titles = { owned = { firstThaw = true, sunkeeper = true }, equipped = "sunkeeper", backfilled = true }
			local first, repairedFirst = load(saved)
			-- a second load of what the server saved: nothing to repair, every id kept
			local loaded, repaired = load(first)
			t.expect(`repairs:{table.concat(repaired, ",")}`).toBe("repairs:")
			t.expect(`first load repairs:{table.concat(repairedFirst, ",")}`).toBe("first load repairs:")
			t.expect(loaded.zones.sanctum).toBe(true)
			for id in SANCTUM_ROWS do
				t.expect(`{id}:{loaded.achievements.done[id]}`).toBe(`{id}:1`)
			end
			t.expect(loaded.emberZones.sanctum).toBe(1)
			-- ALB-01-AC8 keeps the retired counts on disk only.
			t.expect(loaded.embers).toBe(2)
			local view = AlbumLogic.view(loaded)
			for _, key in { "embers", "emberZones", "emberWaiting", "emberFree" } do
				t.expect(view[key] == nil).toBe(true)
			end
			t.expect(loaded.titles.owned.sunkeeper).toBe(true)
			t.expect(loaded.titles.equipped).toBe("sunkeeper")
		end
	)
end
