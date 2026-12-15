--!strict
-- Pets panel sorting (owner 2026-12-04: "add sorting by income"): Logic/PetSort.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local PetSort = require(Shared.Logic.PetSort) :: any
local PetsConfig = require(Shared.Config.Pets) :: any
local EconomyLogic = require(Shared.Logic.EconomyLogic) :: any
local UiText = require(Shared.Config.UiText) :: any

local function incomeOf(rec: any): number
	local sp = PetsConfig.byId[rec.sp]
	return if sp then EconomyLogic.petIncome(rec, sp) else 0
end

-- three species of different rarities from the catalogue
local function pick(rarity: string): string
	for _, sp in PetsConfig.list do
		if sp.rarity == rarity then
			return sp.id
		end
	end
	error(`no {rarity} species`)
end

return function(t: any)
	t.test("Sort button cycles all eight orders and returns to Off", function()
		t.expect(PetSort.DEFAULT).toBe("off")
		t.expect(PetSort.next("off")).toBe("rarity")
		t.expect(PetSort.next("rarity")).toBe("income")
		t.expect(PetSort.next("income")).toBe("newest")
		t.expect(PetSort.next("newest")).toBe("type")
		t.expect(PetSort.next("type")).toBe("size")
		t.expect(PetSort.next("size")).toBe("stars")
		t.expect(PetSort.next("stars")).toBe("follow")
		t.expect(PetSort.next("follow")).toBe("base")
		t.expect(PetSort.next("base")).toBe("off")
		t.expect(PetSort.next("bogus")).toBe("rarity")
		for _, m in PetSort.MODES do
			t.expect(type(UiText.collection.sortBy[m])).toBe("string")
		end
	end)

	t.test("Follow and Base promote only their own pets, even for duplicates and filtered lists", function()
		local pets = {}
		local species = pick("common")
		for i, id in { "a", "b", "c", "d" } do
			pets[id] = { sp = species, sz = 1, va = "normal", at = 100 + i }
		end
		local placement = { followers = { b = true, d = true }, exhibit = { c = true } }
		for mode, expected in { follow = "bdac", base = "cabd", newest = "dcba", off = "abcd" } do
			local ids = { "c", "a", "d", "b" }
			PetSort.sort(pets, ids, mode, incomeOf, placement)
			t.expect(table.concat(ids, "")).toBe(expected)
		end
		local filtered = { "a", "d" }
		PetSort.sort(pets, filtered, "follow", incomeOf, placement)
		t.expect(table.concat(filtered, "")).toBe("da")
		PetSort.sort(pets, filtered, "base", incomeOf, placement)
		t.expect(table.concat(filtered, "")).toBe("ad")
	end)

	t.test("Variant and type filters combine, including secondary tags and normal legacy pets", function()
		local rec = { sp = "ripple_otter", va = "crystal" }
		t.expect(PetSort.matches(rec, "crystal", "Aquatic")).toBe(true)
		t.expect(PetSort.matches(rec, nil, "Beast")).toBe(true)
		t.expect(PetSort.matches(rec, "frost", "Aquatic")).toBe(false)
		t.expect(PetSort.matches(rec, "crystal", "Fairy")).toBe(false)
		t.expect(PetSort.matches({ sp = rec.sp }, "normal", nil)).toBe(true)
	end)

	t.test("Size sorts top tiers by their thawed extent, including tapered rolls", function()
		local pets = {
			a = { sp = "star_mammoth", sz = 2.6 },
			b = { sp = "sphinx_cat", sz = 1 },
			c = { sp = "wandering_bellshrine", sz = 1 },
			d = { sp = "grotto_hydra", sz = 2.6 },
			e = { sp = "solar_phoenix", sz = 1 },
			f = { sp = "star_koi_dragon", sz = 1.6 },
			g = { sp = "beluga", sz = 1.25 },
		}
		local ids = { "a", "b", "c", "d", "e", "f", "g" }
		PetSort.sort(pets, ids, "size", incomeOf)
		-- Hydra 23.6, mammoth 23.4, bellshrine 18, koi 16.275, cat 14, phoenix 12, beluga 11.25.
		t.expect(table.concat(ids, "")).toBe("dacfbeg")
	end)

	t.test("Type groups by primary, size uses physical extent, and stars sorts highest first", function()
		local pets = {
			a = { sp = "snow_penguin", sz = 1, va = "normal", stars = 2, at = 100 },
			b = { sp = "star_mammoth", sz = 1.6, va = "normal", at = 100 },
			c = { sp = "moon_maid", sz = 2, va = "normal", stars = 5, at = 100 },
		}
		for mode, expected in { ["type"] = "abc", size = "bca", stars = "cab" } do
			local ids = { "c", "b", "a" }
			PetSort.sort(pets, ids, mode, incomeOf)
			t.expect(table.concat(ids, "")).toBe(expected)
		end
	end)

	t.test("By income puts the highest earner first; Newest the latest catch; ties keep the rarity order", function()
		local c, r, e = pick("common"), pick("rare"), pick("epic")
		local pets = {
			a = { sp = r, sz = 1, va = "normal", stars = 1, at = 100 },
			b = { sp = c, sz = 1, va = "normal", stars = 3, at = 300 }, -- a ★3 common out-earns the rare
			c = { sp = e, sz = 1, va = "normal", stars = 1, at = 200 },
			d = { sp = c, sz = 1, va = "normal", stars = 1, at = 50 },
		}
		local inc = {}
		for id, rec in pets do
			inc[id] = incomeOf(rec)
		end
		local ids = { "a", "b", "c", "d" }
		PetSort.sort(pets, ids, "income", incomeOf)
		for i = 1, #ids - 1 do
			t.expect(`{ids[i]}>={ids[i + 1]}:{inc[ids[i]] >= inc[ids[i + 1]]}`).toBe(`{ids[i]}>={ids[i + 1]}:true`)
		end
		local newest = { "a", "b", "c", "d" }
		PetSort.sort(pets, newest, "newest", incomeOf)
		t.expect(table.concat(newest, "")).toBe("bcad")
		-- rarity: rarest first (the old order)
		local byRarity = { "d", "b", "a", "c" }
		PetSort.sort(pets, byRarity, "rarity", incomeOf)
		t.expect(byRarity[1]).toBe("c")
		-- a broken income never errors or floats to the top
		local broken = { "a", "b" }
		PetSort.sort(pets, broken, "income", function(rec: any): number
			return if rec == pets.a then 0 / 0 else 1
		end)
		t.expect(broken[1]).toBe("b")
	end)
end
