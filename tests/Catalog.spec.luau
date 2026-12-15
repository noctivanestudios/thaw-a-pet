--!strict
-- CNT-01-AC1 (GAME_SPEC §3 Content): the species catalogue. Pure, runs offline:
-- 169 unique ids (the Mimic Crate remains shelved),
-- 17/17/17/17/22/25/23/31 per zone in chain order, tier totals 30/26/25/23/18/14/14/11/8 in rarity order, every species has a body plan, a
-- feature, a size class and a zone income rate, and every species can come out of a spawn table of its own zone
-- (some ice class's odds there are above 0). BST-00-AC2: each zone's `mix` is its catalogue counts, and the
-- tiers a zone holds are the ones it held before rev 148. Rev 159: a shelved species (Config/Pets.SHELVED)
-- is in no catalogue list and no spawn table, keeps its recipe, and is refused by Pets.listed.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local PetsConfig = require(Shared.Config.Pets) :: any
local Biomes = require(Shared.Config.Biomes) :: any
local Archetypes = require(Shared.Config.Archetypes) :: any
local Rarities = require(Shared.Config.Rarities) :: any
local IceClasses = require(Shared.Config.IceClasses) :: any
local IceLogic = require(Shared.Logic.IceLogic) :: any
local EconomyData = require(Shared.Config.EconomyData) :: any
local Talents = require(Shared.Config.Talents)
local Abilities = require(Shared.Config.Abilities)
local PetTypes = require(Shared.Config.PetTypes)

-- rev 145: a fourth Grotto Epic (Glimmeye); rev 148: 31 species (Honey Queen Epic, owner 2026-12-08); rev
-- 159: the Mimic Crate (Forge Epic) shelved
local TIER_TOTALS = { 30, 26, 25, 23, 18, 14, 14, 11, 8 }
local PER_ZONE = { birch = 17, amber = 17, coral = 17, pine = 17, forge = 22, grotto = 25, polar = 23, sanctum = 31 }
-- the tiers each zone held before rev 148 (C/U/R/E/L/M/Ce/T/D; 1 = held): rev 148 adds none
local TIERS_BEFORE: { [string]: string } = {
	birch = "111110000",
	amber = "111111000",
	coral = "111111000",
	pine = "111111000",
	forge = "111111100",
	grotto = "111111110",
	polar = "111111110",
	sanctum = "111111111",
}

return function(t: any)
	t.test("Guardian species append after Kilncoil with independent identities and reachable ice", function()
		local ids = {
			"caldera_titan",
			"ember_cerberus",
			"abyss_lantern",
			"thorn_regent",
			"moonveil_ray",
			"pale_crown_wyrm",
			"aurora_jelly",
			"thunder_ibex",
			"sundial_mantis",
			"auric_scarab",
			"chime_hare",
			"astrolabe_crane",
			"veiled_eye",
		}
		for i, id in ids do
			local sp = PetsConfig.byNumber[156 + i]
			t.expect(sp.id).toBe(id)
			t.expect(sp.sizeClass).toBe("huge")
			t.expect(sp.rarity)
				.toBe(if i <= 3 then "celestial" elseif i <= 8 or i == 13 then "transcendent" else "divine")
			t.expect((IceLogic.classOdds(sp.biome, "core")[id] or 0) > 0).toBe(true)
			t.expect(IceLogic.classOdds(sp.biome, "large")[id]).toBe(nil)
			t.expect(Archetypes.forSpecies(sp) ~= nil).toBe(true)
			t.expect(PetTypes.label(id) ~= "").toBe(true)
		end
		t.expect(PetsConfig.byId.veiled_eye.name).toBe("Eye of NØ//13")
		t.expect(Archetypes.twistOf("veiled_eye")).toBe("flight")
	end)
	t.test("Kilncoil is a flying Forge construct from Titan ice with its own exhibit talent", function()
		local sp = PetsConfig.byId.kilncoil
		t.expect(PetsConfig.byNumber[156]).toBe(sp)
		t.expect(sp.biome).toBe("forge")
		t.expect(sp.rarity).toBe("epic")
		t.expect(sp.sizeClass).toBe("huge")
		t.expect(PetTypes.has(sp.id, "Construct")).toBe(true)
		t.expect(Talents.kindOf(sp.id)).toBe("capacity")
		t.expect(Archetypes.forSpecies(sp)).toBe("flyer")
		t.expect(Archetypes.twistOf(sp.id)).toBe("flight")
		t.expect(IceLogic.minClass(sp.id)).toBe("titan")
		t.expect(IceLogic.classOdds("forge", "titan")[sp.id] > 0).toBe(true)
		for _, cls in { "small", "medium", "large" } do
			t.expect(IceLogic.classOdds("forge", cls)[sp.id]).toBe(nil)
		end
	end)

	t.test("CNT-01-AC1 169 unique species, 17/17/17/17/22/25/23/31 per zone", function()
		t.expect(#PetsConfig.list).toBe(169)
		t.expect(PetsConfig.byId.sir_briar.name).toBe("Princess Boris")
		t.expect(#PetsConfig.NUMBERED).toBe(#PetsConfig.list)
		local ids, perBiome = {}, {}
		for _, sp in PetsConfig.list do
			t.expect(`{sp.id} unique:{ids[sp.id] == nil}`).toBe(`{sp.id} unique:true`)
			ids[sp.id] = true
			perBiome[sp.biome] = (perBiome[sp.biome] or 0) + 1
		end
		t.expect(#Biomes.list).toBe(8)
		for _, b in Biomes.list do
			t.expect(`{b.id}:{perBiome[b.id] or 0}`).toBe(`{b.id}:{PER_ZONE[b.id]}`)
		end
	end)

	t.test("BST-00-AC3 the new species have a clue and only their assigned talent or skill", function()
		local talents: { [string]: string } = {
			honey_queen = "collector",
			ironclad_golem = "capacity",
			clockwork_centipede = "mastery",
			snapbloom = "catch",
			crowned_slime = "income",
			gildhorn_stag = "cooling",
			shieldhorn = "emergency",
			lumenbark_bear = "thaw",
			wandering_bellshrine = "heat",
		}
		local skills: { [string]: string } = { mist_steed = "sureFoot", radiant_sentinel = "steady" }
		for n = 122, 151 do
			local id = PetsConfig.NUMBERED[n]
			local sp = PetsConfig.byId[id]
			assert(sp.feature:find("%S") and sp.hint:find("%S"), `{id} needs a feature and hint`)
			local talent, skill = Talents.kindOf(id), Abilities.pet[id]
			t.expect(`{id} talent {talent}`).toBe(`{id} talent {talents[id]}`)
			t.expect(`{id} skill {skill and skill.id}`).toBe(`{id} skill {skills[id]}`)
		end
	end)

	t.test("BST-01-AC3 only Frost Slime slides instead of vaulting", function()
		for _, id in { "frost_slime", "tidepool_slime", "sap_slime", "glowcap_slime", "crowned_slime", "gilded_slime" } do
			t.expect(Archetypes.forSpecies(PetsConfig.byId[id])).toBe("jumper")
			t.expect(Archetypes.twistOf(id)).toBe(if id == "frost_slime" then "slide" else nil)
		end
	end)

	t.test("BST-00-AC2 each zone's mix (Biomes, EconomyData) is its catalogue counts; no tier added", function()
		local econ: { [string]: { number } } = {}
		for _, z in EconomyData.zones do
			econ[z.id] = z.mix
		end
		for _, b in Biomes.list do
			local counts, held = {}, {}
			for i, r in Rarities.list do
				local list = (PetsConfig.byBiomeRarity[b.id] or {})[r.id]
				counts[i] = if list then #list else 0
				held[i] = if counts[i] > 0 then "1" else "0"
			end
			local want = table.concat(counts, ",")
			t.expect(`{b.id} Biomes.mix {table.concat(b.mix, ",")}`).toBe(`{b.id} Biomes.mix {want}`)
			t.expect(`{b.id} EconomyData mix {table.concat(econ[b.id] or {}, ",")}`)
				.toBe(`{b.id} EconomyData mix {want}`)
			t.expect(`{b.id} tiers {table.concat(held, "")}`).toBe(`{b.id} tiers {TIERS_BEFORE[b.id]}`)
		end
	end)

	t.test("CNT-01-AC1 tier totals 30/26/25/23/18/14/14/11/8", function()
		t.expect(#Rarities.list).toBe(#TIER_TOTALS)
		local counts = {}
		for _, sp in PetsConfig.list do
			counts[sp.rarity] = (counts[sp.rarity] or 0) + 1
		end
		for i, r in Rarities.list do
			t.expect(`{r.id}:{counts[r.id] or 0}`).toBe(`{r.id}:{TIER_TOTALS[i]}`)
		end
	end)

	t.test("CNT-01-AC1 every species has a body plan, a feature, a size class and a zone income rate", function()
		for _, sp in PetsConfig.list do
			local r = Rarities.byId[sp.rarity]
			local b = Biomes.byId[sp.biome]
			local ok = type(sp.plan) == "string"
				and sp.plan ~= ""
				and type(sp.feature) == "string"
				and sp.feature ~= ""
				and PetsConfig.sizeClassById[sp.sizeClass] ~= nil
				and r ~= nil
				and r.income > 0
				and b ~= nil
				and b.rules.income > 0
			t.expect(`{sp.id}:{ok}`).toBe(`{sp.id}:true`)
		end
	end)

	t.test("The four fairies are unconditional Flyer species in existing rarity pools", function()
		local expected: { [string]: { string } } = {
			sir_briar = { "forge", "legendary" },
			moon_maid = { "grotto", "celestial" },
			cloud_courier = { "polar", "celestial" },
			aurora_princess = { "sanctum", "celestial" },
		}
		for id, row in expected do
			local sp = PetsConfig.listed(id)
			t.expect(sp.biome).toBe(row[1])
			t.expect(sp.rarity).toBe(row[2])
			t.expect(sp.plan).toBe("heroine")
			t.expect(sp.conditions).toBe(nil)
			t.expect(IceLogic.minClass(id)).toBe("medium")
			t.expect(Archetypes.forSpecies(sp)).toBe("flyer")
		end
	end)

	t.test("CNT-01-AC1 every species is obtainable from a spawn table of its zone", function()
		local odds: { [string]: number } = {}
		for _, b in Biomes.list do
			for _, cls in IceClasses.list do
				if cls.spawnWeight > 0 then
					-- a class with no tier in the zone has no table there (classWeights asserts)
					local ok, classOdds = pcall(IceLogic.classOdds, b.id, cls.id)
					if ok then
						for id, p in classOdds do
							if PetsConfig.byId[id].biome == b.id then
								odds[id] = math.max(odds[id] or 0, p)
							end
						end
					end
				end
			end
		end
		for _, sp in PetsConfig.list do
			t.expect(`{sp.id} obtainable:{(odds[sp.id] or 0) > 0}`).toBe(`{sp.id} obtainable:true`)
		end
	end)

	-- Spec rev 159 (owner 2026-12-09: "Shelve it ... no such thing at release"): the Mimic Crate is shelved.
	-- Its recipe stays (byId, for saves made before rev 159 and its return), but no catalogue list, Bestiary
	-- number or spawn table of any zone and class holds it, and Pets.listed refuses it.
	t.test("rev 159 a shelved species is in no list, number or spawn table; its recipe stays", function()
		local ids = {}
		for id, on in PetsConfig.SHELVED do
			if on then
				table.insert(ids, id)
			end
		end
		table.sort(ids)
		t.expect(table.concat(ids, ",")).toBe("mimic_crate")
		t.expect(#PetsConfig.shelved).toBe(1)
		local inList: { [string]: boolean } = {}
		for _, sp in PetsConfig.list do
			inList[sp.id] = true
		end
		for _, sp in PetsConfig.shelved do
			local id = sp.id
			t.expect(PetsConfig.isShelved(id)).toBe(true)
			t.expect(PetsConfig.listed(id)).toBe(nil)
			t.expect(PetsConfig.byId[id]).toBe(sp)
			t.expect(`{id} listed:{inList[id] == true}`).toBe(`{id} listed:false`)
			t.expect(`{id} number:{sp.number}`).toBe(`{id} number:0`)
			t.expect(table.find(PetsConfig.NUMBERED, id)).toBe(nil)
			t.expect(table.find(PetsConfig.byBiome[sp.biome], sp)).toBe(nil)
			t.expect(table.find(PetsConfig.byBiomeRarity[sp.biome][sp.rarity] or {}, sp)).toBe(nil)
			-- the recipe is whole: plan, colours, size class and dex entry
			t.expect(sp.plan ~= "" and #sp.c == 3 and sp.sizeClass ~= "" and sp.dex ~= "").toBe(true)
			for _, b in Biomes.list do
				t.expect(`{id} in {b.id} odds:{IceLogic.speciesOdds(b.id)[id]}`).toBe(`{id} in {b.id} odds:nil`)
				for _, cls in IceClasses.list do
					local ok, classOdds = pcall(IceLogic.classOdds, b.id, cls.id)
					if ok then
						t.expect(`{id} in {b.id} {cls.id}:{classOdds[id]}`).toBe(`{id} in {b.id} {cls.id}:nil`)
					end
					for _, r in Rarities.list do
						t.expect(table.find(IceLogic.allowed(b.id, r.id, cls.id), sp)).toBe(nil)
					end
				end
			end
		end
		-- the catalogue's own species pass, unknown and malformed ids do not
		t.expect(PetsConfig.listed("birch_fawn")).toBe(PetsConfig.byId.birch_fawn)
		t.expect(PetsConfig.listed("no_such_pet")).toBe(nil)
		t.expect(PetsConfig.listed(7)).toBe(nil)
		t.expect(PetsConfig.isShelved("birch_fawn")).toBe(false)
		t.expect(PetsConfig.isShelved(nil)).toBe(false)
	end)

	-- ZON-04-AC1 (GAME_SPEC R25, R33): the launch conditions. Exactly twelve species carry conditions:
	-- five Pine night animals (rev 148: the Will-o'-Wisp), two Polar Aurora Night species, the Grotto's
	-- night-only Glimmeye (spec rev 145) and (rev 148, BST-00-AC4) four Radiant Scar species of the
	-- inner part only (area "inner"); every tier of a zone keeps a species without conditions; Nightveil
	-- Kitsune (Pine's only Mythic) has none. Obtainability of the conditioned ones (their spawn share
	-- when the condition holds) is the test above and tests/Conditions.spec.
	t.test("ZON-04-AC1 twelve conditioned species; every tier of a zone keeps an unconditioned one", function()
		local NIGHT: { [string]: string } = {
			pine_bat = "pine",
			night_moth = "pine",
			moon_owl = "pine",
			midnight_puma = "pine",
			will_o_wisp = "pine", -- rev 148
			glimmeye = "grotto", -- rev 145
		}
		local AURORA = { aurora_reindeer = true, starlight_moth = true }
		local INNER =
			{ radiant_sentinel = true, gildhorn_stag = true, lumenbark_bear = true, wandering_bellshrine = true }
		local found = {}
		for _, sp in PetsConfig.list do
			local c = sp.conditions
			if c ~= nil then
				local kind = if c.time == "night"
						and c.weather == nil
						and c.area == nil
					then "night"
					elseif
						c.time == nil
						and c.area == nil
						and type(c.weather) == "table"
						and #c.weather == 1
						and c.weather[1] == "aurora"
					then "aurora"
					elseif c.time == nil and c.weather == nil and c.area == "inner" then "inner"
					else "other"
				table.insert(found, `{sp.id}:{sp.biome}:{kind}`)
			end
		end
		table.sort(found)
		local want = {}
		for id, zone in NIGHT do
			table.insert(want, `{id}:{zone}:night`)
		end
		for id in AURORA do
			table.insert(want, `{id}:polar:aurora`)
		end
		for id in INNER do
			table.insert(want, `{id}:sanctum:inner`)
		end
		table.sort(want)
		t.expect(table.concat(found, ",")).toBe(table.concat(want, ","))
		t.expect(PetsConfig.byId.nightveil_kitsune.conditions).toBe(nil)
		for _, b in Biomes.list do
			for _, r in Rarities.list do
				local list = (PetsConfig.byBiomeRarity[b.id] or {})[r.id]
				if list and #list > 0 then
					local free = 0
					for _, sp in list do
						if sp.conditions == nil then
							free += 1
						end
					end
					t.expect(`{b.id}/{r.id} free:{free > 0}`).toBe(`{b.id}/{r.id} free:true`)
				end
			end
		end
	end)
end
