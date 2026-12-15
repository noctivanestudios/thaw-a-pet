--!strict
-- ECO-02 (spec rev 39/43): the retuned price ladder and the Spark and Field Notes tables, read from
-- EconomyData.json by the game (Config/Economy, Config/Biomes, Logic/SparkLogic). Pure; also runs offline under Lune:
--   lune run tools/sim/run_specs.luau Economy.spec
-- The pacing itself is checked by `node tools/sim/economy_sim.mjs --check` (docs/ECONOMY_SIM.md).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local EconomyData = require(Shared.Config.EconomyData) :: any
local Economy = require(Shared.Config.Economy) :: any
local Biomes = require(Shared.Config.Biomes) :: any
local SparkLogic = require(Shared.Logic.SparkLogic) :: any
local PurchaseLogic = require(Shared.Logic.PurchaseLogic) :: any

return function(t: any)
	-- Codex audit B18: Config/Economy kept a second boost cap and Core Ice timings that nothing read
	-- (the Core Ice respawn had moved to Systems/Ice, 60 s against the stale 7 min).
	t.test("audit B18 one boost cap (PurchaseLogic, R14 4 h); no stale Core Ice timings in Economy", function()
		t.expect(PurchaseLogic.BOOST_MAX_SECONDS).toBe(4 * 3600)
		for _, key in { "BOOST_MAX_SECONDS", "CORE_INTERVAL", "CORE_FIRST", "CORE_LIFETIME", "CORE_SEAMS" } do
			t.expect(`{key} {Economy[key]}`).toBe(`{key} nil`)
		end
	end)

	t.test("ECO-02-AC6 zone unlocks and heater prices rise at every step", function()
		for i = 2, #EconomyData.zones do
			if not (EconomyData.zones[i].unlock > EconomyData.zones[i - 1].unlock) then
				error(`zone {i} unlock does not rise`)
			end
			t.expect(Biomes.list[i].unlock).toBe(EconomyData.zones[i].unlock)
		end
		for i = 2, #EconomyData.heaters do
			if not (EconomyData.heaters[i].price > EconomyData.heaters[i - 1].price) then
				error(`heater {i} price does not rise`)
			end
		end
	end)

	t.test("ECO-02-AC6 the last heater is the most expensive purchase, below 1e18 and the 2^53 wallet", function()
		local last = EconomyData.heaters[#EconomyData.heaters].price
		for _, z in EconomyData.zones do
			t.expect(z.unlock < last).toBe(true)
		end
		t.expect(last < 1e18).toBe(true)
		t.expect(last < Economy.MAX_COINS).toBe(true)
		t.expect(math.floor(last) == last).toBe(true)
	end)

	t.test(
		"ECO-02-AC6 fixed points: Heat Gun 100, Thermal Blaster 600, Amber 1,000 (UPG-01, ZON-01; rev 136)",
		function()
			t.expect(EconomyData.heaters[2].price).toBe(100)
			t.expect(EconomyData.heaters[3].price).toBe(600) -- rev 122 retune (were 900 / 1,500)
			t.expect(EconomyData.zones[2].unlock).toBe(1000) -- rev 136 (rev 122: 1,300)
		end
	)

	t.test("ECO-02-AC6 Spark table: 9 grades, weights sum 10000, factors rise, highest / lowest < 1.5", function()
		local spark = EconomyData.spark
		t.expect(#spark.weights).toBe(9)
		t.expect(#spark.factors).toBe(9)
		local total, mean = 0, 0
		for i = 1, 9 do
			total += spark.weights[i]
			mean += spark.weights[i] * spark.factors[i]
			if i > 1 and not (spark.factors[i] > spark.factors[i - 1]) then
				error(`factor {i} does not rise`)
			end
			-- the game reads the same numbers (Logic/SparkLogic, QLT-01)
			t.expect(SparkLogic.WEIGHTS[i]).toBe(spark.weights[i])
			t.expect(SparkLogic.FACTORS[i]).toBe(spark.factors[i])
			t.expect(SparkLogic.LETTERS[i]).toBe(spark.letters[i])
		end
		t.expect(total).toBe(10000)
		t.expect(spark.factors[9] / spark.factors[1] < 1.5).toBe(true)
		-- §3 Spark: mean x1.021 (rev 170: C median; was 1.027); S+ is 1 in 10,000
		t.expect(math.abs(mean / 10000 - 1.021) < 0.002).toBe(true)
		t.expect(spark.weights[9]).toBe(1)
	end)

	t.test("ECO-02-AC6 Field Notes rewards come from EconomyData (R28, rev 44)", function()
		t.expect(Economy.NOTE_SHARE).toBe(EconomyData.notes.share)
		t.expect(Economy.NOTE_LAST_STEP).toBe(EconomyData.notes.lastStep)
		t.expect(EconomyData.notes.share > 0 and EconomyData.notes.share < 1).toBe(true)
		-- Birch notes stay small next to the Heat Gun (the sim keeps it at 45 s or later; 49 s at rev 51)
		t.expect(EconomyData.notes.share * EconomyData.zones[2].unlock < EconomyData.heaters[2].price).toBe(true)
	end)

	t.test("CNT-02-AC6 all species, stars, Spark grades and colors preserve income and thaw Coins", function()
		local logic = require(Shared.Logic.EconomyLogic) :: any
		local pets = require(Shared.Config.Pets) :: any
		local variants = require(Shared.Config.Variants) :: any
		local types = require(Shared.Config.PetTypes) :: any
		for _, sp in pets.list do
			for stars = 1, 5 do
				for sk = 1, SparkLogic.COUNT do
					local pet = { sp = sp.id, stars = stars, sk = sk, sz = 1, va = "normal" }
					local baseline = logic.petIncome(pet, sp)
					assert((baseline == 0) == types.has(sp.id, "Fairy"), sp.id)
					for _, look in variants.list do
						pet.va = look.id
						assert(logic.petIncome(pet, sp) == baseline, sp.id)
						assert(logic.thawCoins(pet, sp) == 15 * baseline, sp.id)
					end
				end
			end
		end
	end)

	-- Rev 51 (owner): "if it's only because the pet is small, remove this modifier altogether" and the
	-- First Thaw stamp mechanic is gone. Income = zone base x rarity x 2^(star-1) x Spark (rev 122:
	-- the variant is visual only, CNT-02-AC6).
	t.test("rev 51 / rev 122 pet income ignores the rolled size, a saved season stamp and the variant", function()
		local EconomyLogic = require(Shared.Logic.EconomyLogic) :: any
		local species = { rarity = "rare", biome = "amber" }
		local base = EconomyData.rarities[3].income * EconomyData.zones[2].income -- rare x Amber base
		local function income(pet: any): number
			return EconomyLogic.petIncome(pet, species)
		end
		local small = income({ sp = "x", sz = 0.8, va = "normal" })
		t.expect(small).toBe(base * SparkLogic.factor(nil))
		t.expect(income({ sp = "x", sz = 2.6, va = "normal" })).toBe(small)
		t.expect(income({ sp = "x", sz = 0.8, va = "normal", st = "s1" } :: any)).toBe(small)
		-- rev 122: every variant (Starfall too) earns and pays on its catch what Normal does
		local seen = 0
		for va in Economy.VARIANT_IDS do
			seen += 1
			t.expect(income({ sp = "x", sz = 1.3, va = va })).toBe(small)
			t.expect(EconomyLogic.thawCoins({ sp = "x", sz = 1.3, va = va, sk = 6 }, species))
				.toBe(EconomyLogic.thawCoins({ sp = "x", sz = 1.3, va = "normal", sk = 6 }, species))
		end
		t.expect(seen).toBe(6) -- normal, frost, golden, crystal, starfall, radiant (rev 147)
		t.expect(Economy.VARIANT_INCOME).toBe(nil)
		for _, v in EconomyData.variants do
			t.expect(v.income).toBe(nil)
		end
		-- stars and Spark still count
		t.expect(income({ sp = "x", sz = 1.3, va = "normal", stars = 3 })).toBe(small * 2 ^ 2)
		local graded = income({ sp = "x", sz = 1.3, va = "normal", sk = 8 })
		t.expect(math.abs(graded - base * SparkLogic.factor(8)) < 1e-9).toBe(true)
		-- R6: the thaw reward is 15 s of that income, size or not
		t.expect(EconomyLogic.thawCoins({ sp = "x", sz = 2.1, va = "normal" }, species)).toBe(15 * small)
		-- the stamp's numbers are gone from Config/Economy
		t.expect(Economy.STAMP_INCOME).toBe(nil)
		t.expect(Economy.STAMP_ID).toBe(nil)
		t.expect(Economy.STAMP_UNTIL).toBe(nil)
	end)

	-- Spec rev 106 (OVH-02-AC3): the rev 39/44 Overdrive meter is retired; its numbers are gone and the
	-- vents keep theirs (the power modes' numbers: tests/Power.spec)
	t.test("OVH-02-AC3: EconomyData has no overdrive block; vents and power modes have theirs", function()
		t.expect(EconomyData.overdrive).toBe(nil)
		t.expect(EconomyData.vents.radius).toBe(14)
		t.expect(EconomyData.vents.mult).toBe(1.2)
		t.expect(EconomyData.power.overdrive.melt).toBe(1.5)
	end)

	t.test("R20 rev 139: a re-frozen block's window grows with its expected thaw time, at least 90 s", function()
		-- review 2026-12-08 medium 2: a literal 90 s left a Divine in a Titan block (108 s of dwell at the
		-- re-frozen x2) no time to finish; trace_sim --only refreeze gates the numbers
		local EconomyLogic = require(Shared.Logic.EconomyLogic) :: any
		local R = EconomyData.refreeze
		t.expect(R.thawFactor).toBe(2)
		t.expect(R.windowMin).toBe(90)
		t.expect(R.windowFactor).toBe(2.5)
		t.expect(EconomyLogic.REFREEZE_FACTOR).toBe(R.thawFactor)
		-- the expected time: class seconds x rarity / the thaw factor (R14 at full-speed Heat, speed 1)
		t.expect(EconomyLogic.refreezeExpected("titan", "divine")).toBe(18 * 12 / 2)
		t.expect(EconomyLogic.refreezeExpected("small", "common")).toBe(6 / 2)
		t.expect(EconomyLogic.refreezeExpected("titan", "divine", 1)).toBe(18 * 12)
		-- the window: never under windowMin, windowFactor x expected above it, whole seconds
		t.expect(EconomyLogic.refreezeSeconds("small", "common")).toBe(90)
		t.expect(EconomyLogic.refreezeSeconds("titan", "divine")).toBe(270)
		t.expect(EconomyLogic.refreezeSeconds("large", "divine")).toBe(210)
		t.expect(EconomyLogic.refreezeSeconds("medium", "transcendent")).toBe(107) -- ceil(2.5 x 42.5)
		local Rarities = require(Shared.Config.Rarities) :: any
		local IceClasses = require(Shared.Config.IceClasses) :: any
		for _, cls in IceClasses.list do
			local last = 0
			for _, r in Rarities.list do
				local w = EconomyLogic.refreezeSeconds(cls.id, r.id)
				t.expect(w >= R.windowMin).toBe(true)
				t.expect(w >= R.windowFactor * EconomyLogic.refreezeExpected(cls.id, r.id) - 1e-9).toBe(true)
				t.expect(w == math.floor(w)).toBe(true)
				t.expect(w >= last).toBe(true) -- a rarer pet never gets less time
				last = w
			end
		end
		-- a malformed factor reads as the re-frozen one
		t.expect(EconomyLogic.refreezeSeconds("titan", "divine", 0)).toBe(270)
		t.expect(EconomyLogic.refreezeSeconds("titan", "divine", -1)).toBe(270)
	end)
end
