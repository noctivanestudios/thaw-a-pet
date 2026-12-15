--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Economy = require(Shared.Config.Economy)
local Pets = require(Shared.Config.Pets)
local Variants = require(Shared.Config.Variants)
local EconomyLogic = require(Shared.Logic.EconomyLogic)
local ExhibitLogic = require(Shared.Logic.ExhibitLogic)
local PetLogic = require(Shared.Logic.PetLogic)
local SparkLogic = require(Shared.Logic.SparkLogic)
local SparkView = require(Shared.Logic.SparkView)

local FAIRIES = { "moon_maid", "cloud_courier", "aurora_princess", "sir_briar" }

local function incomeOf(pet: EconomyLogic.PetLike): number
	return EconomyLogic.petIncome(pet, assert(Pets.get(pet.sp)))
end

return function(t: any)
	t.test("Fairy stars, Sparks, variants and boosts all keep catch and exhibit earnings at zero", function()
		local perks = { doubleCoins = true, incomeRush = true }
		local multiplier = EconomyLogic.incomeMult(perks, 0.2)
		t.expect(multiplier > 1).toBe(true)
		for _, id in FAIRIES do
			local species = assert(Pets.get(id))
			local legacyPet = { sp = id, sz = 1, va = "normal" }
			t.expect(incomeOf(legacyPet)).toBe(0)
			t.expect(EconomyLogic.thawCoins(legacyPet, species)).toBe(0)
			for _, variant in Variants.list do
				for stars = 1, Economy.MAX_STAR do
					for spark = 1, SparkLogic.COUNT do
						local pet = { sp = id, sz = 1.3, va = variant.id, stars = stars, sk = spark }
						t.expect(incomeOf(pet) * multiplier).toBe(0)
						t.expect(EconomyLogic.thawCoins(pet, species) * EconomyLogic.coinMult(perks)).toBe(0)
					end
				end
			end
		end
	end)

	t.test("Fairy Spark keeps its grade without previewing an income bonus", function()
		local top = SparkLogic.COUNT
		t.expect(SparkView.value(top, EconomyLogic.earnsPetIncome(FAIRIES[1]))).toBe(SparkLogic.letter(top))
		t.expect(SparkView.line(top, EconomyLogic.earnsPetIncome(FAIRIES[1]))).toBe(SparkView.chip(top))
		t.expect(string.find(SparkView.value(top, EconomyLogic.earnsPetIncome("puddlehop")), "income") ~= nil)
			.toBe(true)
	end)

	t.test("Fairy exhibit previews and collectors earn zero while ordinary pets earn Coins", function()
		local fairy =
			{ sp = "aurora_princess", sz = 1, va = "radiant", stars = Economy.MAX_STAR, sk = SparkLogic.COUNT }
		local displayed = assert(ExhibitLogic.parseDescriptor(ExhibitLogic.descriptor(fairy)))
		local fairyRate = incomeOf(displayed)
		t.expect(fairyRate).toBe(0)
		t.expect(ExhibitLogic.cap(fairyRate)).toBe(0)
		t.expect(ExhibitLogic.accrue(0, fairyRate, 60)).toBe(0)
		t.expect(ExhibitLogic.accrue(28, fairyRate, 600)).toBe(28)
		local normal = { sp = "puddlehop", sz = 1, va = "normal" }
		local ordinaryRate = incomeOf(normal)
		t.expect(ordinaryRate > 0).toBe(true)
		t.expect(EconomyLogic.thawCoins(normal, assert(Pets.get(normal.sp))) > 0).toBe(true)
		t.expect(ExhibitLogic.accrue(0, fairyRate + ordinaryRate, 60)).toBe(ExhibitLogic.accrue(0, ordinaryRate, 60))
	end)

	t.test("Keep best compares fairy stars and Spark within each species and variant", function()
		local pets = {}
		for _, id in FAIRIES do
			pets[`a_{id}`] = { sp = id, sz = 1, va = "normal", stars = 1, sk = SparkLogic.COUNT }
			pets[`b_{id}`] = { sp = id, sz = 1, va = "normal", stars = 2, sk = 1 }
			pets[`c_{id}`] = { sp = id, sz = 1, va = "normal", stars = 2, sk = SparkLogic.COUNT }
			pets[`g_{id}`] = { sp = id, sz = 1, va = "golden", stars = 1, sk = 1 }
		end
		local selected = PetLogic.keepBest(
			pets,
			{ exhibit = {}, followers = {} },
			{ keep = 1, upTo = 99, top = true },
			incomeOf
		)
		t.expect(#selected).toBe(2 * #FAIRIES)
		for _, id in FAIRIES do
			t.expect(table.find(selected, `a_{id}`) ~= nil).toBe(true)
			t.expect(table.find(selected, `b_{id}`) ~= nil).toBe(true)
		end
	end)
end
