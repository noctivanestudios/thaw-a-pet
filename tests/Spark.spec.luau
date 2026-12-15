--!strict
-- QLT-01: Spark server core (GAME_SPEC R26, R9, R20, §3 Spark, §5; spec rev 39).
-- Unit (pure Shared/Logic/SparkLogic, EconomyLogic, PetLogic, ExhibitLogic and Server/Data/Migrate; these
-- run offline in Lune: `lune run tools/sim/run_specs.luau Spark.spec`):
--   AC1 1e6 seeded rolls against the R26 weights (tolerance bands and chi-square), the exact draw
--       bounds, the factors and their weighted mean; the roll is one integer draw and nothing else;
--   AC2 the income table over every zone, class size range, rarity and grade;
--   AC4 fixture profiles through Migrate.run + Migrate.sanitize (missing / invalid sk -> C+, album
--       best from the owned pets, stats.byGrade empty, schema version 2, garbage never throws);
--   AC5 evolution keeps the best grade; the album best never goes down; catches counted by grade;
--   the pen descriptor carries the grade so the pen's income text matches the server's.
-- Engine (Play with a player, through QA runTests; skipped otherwise):
--   AC3 every block has a grade from spawn (attribute Spark), the caught pet has its prize's grade,
--       re-freeze, expiry, a contested reservation and a crack from another source never reroll it, and
--       forged grade arguments change nothing;
--   AC5 the QA grant takes a grade (Studio + allowlist), PetEvolve keeps the best grade, the album best
--       and stats.byGrade update on every catch and survive release and trade.

local QaTarget = require(script.Parent.QaTarget) :: any
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SparkLogic = require(Shared.Logic.SparkLogic) :: any
local SparkDisplay = require(Shared.Config.SparkDisplay) :: any
local EconomyLogic = require(Shared.Logic.EconomyLogic) :: any
local ExhibitLogic = require(Shared.Logic.ExhibitLogic) :: any
local PetLogic = require(Shared.Logic.PetLogic) :: any
local IceLogic = require(Shared.Logic.IceLogic) :: any
local Biomes = require(Shared.Config.Biomes) :: any
local Rarities = require(Shared.Config.Rarities) :: any
local IceClasses = require(Shared.Config.IceClasses) :: any
local PetsConfig = require(Shared.Config.Pets) :: any
local EconomyData = require(Shared.Config.EconomyData) :: any

local NAN = 0 / 0

-- R26, §3 Spark (owner 2026-12-04): fixed by the spec, so the test pins them.
local WEIGHTS = { 150, 450, 1000, 3700, 2300, 1400, 800, 199, 1 }
local FACTORS = { 0.85, 0.90, 0.96, 1.00, 1.03, 1.07, 1.13, 1.20, 1.25 }
local LETTERS = { "F", "D", "C-", "C", "C+", "B", "A", "S", "S+" }
local BOUNDS = { 150, 600, 1600, 5300, 7600, 9000, 9800, 9999 }

-- An engine service, or nil offline (the Lune environment emulates only the storage trees).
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

local function near(a: number, b: number, rel: number?): boolean
	return math.abs(a - b) <= (rel or 1e-12) * math.max(1, math.abs(b))
end

local function speciesOf(rarity: string, skip: number?): string
	local n = 0
	for _, sp in PetsConfig.list do
		if sp.rarity == rarity then
			n += 1
			if n > (skip or 0) then
				return sp.id
			end
		end
	end
	error(`no {rarity} species`)
end

local function rec(id: string, sp: string, sz: number, sk: any): any
	return { id = id, sp = sp, sz = sz, va = "normal", stars = 1, sk = sk, lk = false, bd = false, src = "qa", at = 0 }
end

local function count(tab: { [any]: any }): number
	local n = 0
	for _ in tab do
		n += 1
	end
	return n
end

local function has(list: { string }, value: string): boolean
	return table.find(list, value) ~= nil
end

return function(t: any)
	t.test("QLT-01-AC1 1e6 seeded rolls match the R26 weights; exact draw bounds; factors and mean", function()
		-- the data is the spec's
		t.expect(SparkLogic.COUNT).toBe(9)
		t.expect(SparkLogic.TOTAL).toBe(10000)
		t.expect(SparkLogic.DEFAULT).toBe(4)
		for g = 1, 9 do
			t.expect(SparkLogic.WEIGHTS[g]).toBe(WEIGHTS[g])
			t.expect(SparkLogic.FACTORS[g]).toBe(FACTORS[g])
			t.expect(SparkLogic.LETTERS[g]).toBe(LETTERS[g])
			t.expect(SparkLogic.letter(g)).toBe(LETTERS[g])
		end
		t.expect(SparkLogic.LETTERS[SparkLogic.DEFAULT]).toBe("C")
		-- integer bounds: r maps to the next grade exactly after each cumulative weight
		t.expect(SparkLogic.fromDraw(1)).toBe(1)
		for g, b in BOUNDS do
			t.expect(SparkLogic.CUMULATIVE[g]).toBe(b)
			if SparkLogic.fromDraw(b) ~= g or SparkLogic.fromDraw(b + 1) ~= g + 1 then
				error(`bound {b}: {SparkLogic.fromDraw(b)} then {SparkLogic.fromDraw(b + 1)}, want {g} then {g + 1}`)
			end
		end
		t.expect(SparkLogic.fromDraw(10000)).toBe(9)
		-- 1e6 rolls from a seeded Random: each share within 0.15 % absolute, 50..160 S+, chi-square
		-- below the 0.1 % critical value for 8 degrees of freedom (26.12)
		local rng = Random.new(20261204)
		local N = 1000000
		local counts = table.create(9, 0)
		for _ = 1, N do
			local g = SparkLogic.roll(rng)
			counts[g] += 1
		end
		local chi2 = 0
		for g, w in WEIGHTS do
			local share = counts[g] / N
			local expected = w / 10000
			if math.abs(share - expected) > 0.0015 then
				error(`grade {LETTERS[g]}: share {share}, want {expected} +- 0.0015`)
			end
			local e = expected * N
			chi2 += (counts[g] - e) ^ 2 / e
		end
		if counts[9] < 50 or counts[9] > 160 then
			error(`{counts[9]} S+ rolls in 1e6, want 50..160`)
		end
		if chi2 >= 26.12 then
			error(`chi-square {chi2} >= 26.12 (df 8, p 0.001)`)
		end
		print(string.format("[QLT-01] 1e6 rolls: chi-square %.2f (df 8), S+ %d", chi2, counts[9]))
		-- every grade earns more than the one below; weighted mean 1.021 +- 0.002 (rev 170; was 1.027)
		local mean = 0
		for g = 1, 9 do
			if g > 1 and not (FACTORS[g] > FACTORS[g - 1]) then
				error(`factor {g} not above {g - 1}`)
			end
			mean += WEIGHTS[g] * FACTORS[g] / 10000
		end
		t.expect(math.abs(mean - 1.021) <= 0.002).toBe(true)
	end)

	t.test("QLT-01-AC3 unit: the roll is one integer draw from its Random and takes nothing else", function()
		-- one parameter (the Random): no weather, boost, pass or product can enter it
		local arity, variadic = debug.info(SparkLogic.roll, "a")
		t.expect(arity).toBe(1)
		t.expect(variadic).toBe(false)
		-- exactly one NextInteger(1, TOTAL) draw: the stream after a roll equals the stream after one draw
		local a = Random.new(77)
		local b = a:Clone()
		local g = SparkLogic.roll(a)
		local r = b:NextInteger(1, SparkLogic.TOTAL)
		t.expect(g).toBe(SparkLogic.fromDraw(r))
		t.expect(a:NextInteger(1, 2 ^ 30)).toBe(b:NextInteger(1, 2 ^ 30))
		-- the shared rolls carry no grade: Systems/Ice draws it once per block (Ice.spawnBlock), and a
		-- re-frozen block reuses its prize's roll, so there is no second draw anywhere
		local starter = Biomes.starter.id
		t.expect(IceLogic.rollClass(starter, "small", Random.new(3), 0).sk).toBe(nil)
		t.expect(IceLogic.fixed(speciesOf("common"), 0).sk).toBe(nil)
	end)

	t.test("QLT-01 unit: grade helpers reject garbage; the album best never goes down; catches by grade", function()
		for g = 1, 9 do
			t.expect(SparkLogic.isGrade(g)).toBe(true)
			t.expect(SparkLogic.sanitize(g)).toBe(g)
			t.expect(SparkLogic.factor(g)).toBe(FACTORS[g])
		end
		local garbage: { any } = { 0, 10, 4.5, -1, NAN, math.huge, -math.huge, "7" :: any, true :: any, {} :: any }
		for _, bad in garbage do
			t.expect(SparkLogic.isGrade(bad)).toBe(false)
			t.expect(SparkLogic.sanitize(bad)).toBe(4)
			t.expect(SparkLogic.factor(bad)).toBe(1) -- no grade: the income without Spark
			t.expect(SparkLogic.letter(bad)).toBe("C")
		end
		t.expect(SparkLogic.isGrade(nil)).toBe(false)
		t.expect(SparkLogic.sanitize(nil)).toBe(4)
		t.expect(SparkLogic.factor(nil)).toBe(1)
		t.expect(SparkLogic.best({ 2, 6, 5 })).toBe(6)
		t.expect(SparkLogic.best({ "x", 2, 3 } :: { any })).toBe(4) -- an invalid grade counts as C (rev 170)
		t.expect(SparkLogic.best({ 9, 1 })).toBe(9)
		t.expect(SparkLogic.best({})).toBe(4)
		-- album best: first sets it, higher raises it, lower never lowers it
		local entry: any = { d = true, v = {} }
		local rose, before = SparkLogic.noteBest(entry, 6)
		t.expect(rose).toBe(true)
		t.expect(before).toBe(nil)
		t.expect(entry.b).toBe(6)
		rose, before = SparkLogic.noteBest(entry, 3)
		t.expect(rose).toBe(false)
		t.expect(before).toBe(6)
		t.expect(entry.b).toBe(6)
		rose, before = SparkLogic.noteBest(entry, 9)
		t.expect(rose).toBe(true)
		t.expect(before).toBe(6)
		t.expect(entry.b).toBe(9)
		t.expect((SparkLogic.noteBest(entry, NAN))).toBe(false)
		t.expect((SparkLogic.noteBest(nil, 9))).toBe(false)
		t.expect(entry.b).toBe(9)
		-- catches by grade: keys "1".."9", whole counts
		local stats: any = { freed = 0 }
		SparkLogic.countCatch(stats, 6)
		SparkLogic.countCatch(stats, 6)
		SparkLogic.countCatch(stats, 9)
		SparkLogic.countCatch(stats, 4.5)
		SparkLogic.countCatch(stats, "6")
		t.expect(stats.byGrade["6"]).toBe(2)
		t.expect(stats.byGrade["9"]).toBe(1)
		t.expect(count(stats.byGrade)).toBe(2)
		stats.byGrade["3"] = NAN
		SparkLogic.countCatch(stats, 3)
		t.expect(stats.byGrade["3"]).toBe(1)
	end)

	t.test(
		"QLT-01-AC2 income = income without Spark x factor; no rarity overlap; best Common < poorest Rare",
		function()
			local checked = 0
			for _, zone in Biomes.list do
				for ri, r in Rarities.list do
					local species = { rarity = r.id, biome = zone.id }
					for _, cls in IceClasses.list do
						for _, sz in cls.size do
							local pet: any = { sp = "x", sz = sz, va = "normal", stars = 1 }
							local plain = EconomyLogic.petIncome(pet, species)
							for g = 1, 9 do
								pet.sk = g
								local v = EconomyLogic.petIncome(pet, species)
								if not near(v, plain * FACTORS[g]) then
									error(`{zone.id} {r.id} {cls.id} {sz} grade {g}: {v} vs {plain * FACTORS[g]}`)
								end
								-- thaw Coins are 15 s of that income (R6), so they carry the factor too
								if
									not near(EconomyLogic.thawCoins(pet, species), EconomyData.thawRewardSeconds * v)
								then
									error(`thaw Coins without the Spark factor ({zone.id} {r.id} grade {g})`)
								end
								checked += 1
							end
							pet.sk = nil
							-- this tier's best grade stays below the next tier's worst (rev 51: at any size,
							-- the size no longer changes income)
							local nextR = Rarities.list[ri + 1]
							if nextR then
								pet.sk = 9
								local top = EconomyLogic.petIncome(pet, species)
								pet.sk = 1
								local low = EconomyLogic.petIncome(pet, { rarity = nextR.id, biome = zone.id })
								pet.sk = nil
								if not (top < low) then
									error(`{zone.id} size {sz}: best {r.id} {top} >= worst {nextR.id} {low}`)
								end
							end
						end
					end
				end
				-- the owner's worst case: the best Common (S+) earns below the poorest Rare (F), ratio
				-- 1.25 / (3 x 0.85) = 0.49 in every zone (0.77 until rev 51, when size still counted: the
				-- biggest Medium against the smallest Small)
				local medium, small = IceClasses.get("medium"), IceClasses.get("small")
				local bestCommon = EconomyLogic.petIncome(
					{ sp = "x", sz = medium.size[2], va = "normal", stars = 1, sk = 9 },
					{ rarity = "common", biome = zone.id }
				)
				local poorestRare = EconomyLogic.petIncome(
					{ sp = "x", sz = small.size[1], va = "normal", stars = 1, sk = 1 },
					{ rarity = "rare", biome = zone.id }
				)
				t.expect(bestCommon < poorestRare).toBe(true)
				t.expect(string.format("%.2f", bestCommon / poorestRare)).toBe("0.49")
			end
			t.expect(checked > 0).toBe(true)
			-- and Common never comes from a Large or bigger block (class pools), so that case is the worst
			local pairs = 0
			for _, zone in Biomes.list do
				for _, cls in IceClasses.list do
					if cls.order >= IceClasses.get("large").order then
						local ok, odds = pcall(IceLogic.classOdds, zone.id, cls.id)
						if ok then
							pairs += 1
							for spId, p in odds do
								if p > 0 and PetsConfig.byId[spId].rarity == "common" then
									error(`{zone.id} {cls.id} can hold the Common {spId}`)
								end
							end
						end
					end
				end
			end
			t.expect(pairs > 0).toBe(true)
			-- tuning bound: highest / lowest factor < 1.5 (the Common -> Uncommon step)
			t.expect(FACTORS[9] / FACTORS[1] < 1.5).toBe(true)
		end
	)

	t.test("QLT-01-AC4 fixture profiles load through Migrate and sanitize: invalid sk -> C, album best", function()
		local Migrate = require(ServerScriptService.Server.Data.Migrate) :: any
		local Template = require(ServerScriptService.Server.Data.Template) :: any
		local A, B, C, D = speciesOf("common"), speciesOf("common", 1), speciesOf("uncommon"), speciesOf("rare")
		local data: any = {
			version = 2,
			coins = 50,
			pets = {
				none = rec("none", A, 1, nil), -- saved before Spark
				zero = rec("zero", A, 1, 0),
				ten = rec("ten", A, 1, 10),
				frac = rec("frac", A, 1, 4.5),
				nan = rec("nan", A, 1, NAN),
				str = rec("str", A, 1, "7"),
				lowB = rec("lowB", B, 1, 2),
				highB = rec("highB", B, 1.2, 6),
				topD = rec("topD", D, 1, 9),
			},
			album = {
				[A] = { d = true, v = { base = true } } :: any,
				[B] = { d = true, v = { base = true }, b = "x" } :: any, -- invalid best: refilled
				[C] = { d = true, v = { base = true } } :: any, -- no pet owned: no best
				[D] = { d = true, v = { base = true }, b = 7 } :: any, -- a valid best is kept as it is
			},
			stats = { freed = 9 }, -- saved before byGrade
		}
		t.expect((Migrate.supported(data))).toBe(true)
		Migrate.run(data)
		local repaired = Migrate.sanitize(data)
		-- additive: no schema bump for Spark (since: rev 60's follower step, FOL-01, and rev 111's
		-- achievements step, ACH-01; spec rev 133 builds are additive too; spec rev 156's Core Ice stamp is
		-- the step to 5)
		t.expect(data.version).toBe(7)
		t.expect(Migrate.CURRENT).toBe(7)
		t.expect(Template.version).toBe(7)
		for _, id in { "none", "zero", "ten", "frac", "nan", "str" } do
			t.expect(data.pets[id].sk).toBe(4)
		end
		t.expect(data.pets.lowB.sk).toBe(2)
		t.expect(data.pets.highB.sk).toBe(6)
		t.expect(data.pets.topD.sk).toBe(9)
		-- album best from the best owned grade of the species
		t.expect(data.album[A].b).toBe(4)
		t.expect(data.album[B].b).toBe(6)
		t.expect(data.album[C].b).toBe(nil)
		t.expect(data.album[D].b).toBe(7)
		-- stats.byGrade starts empty; the other stats are kept
		t.expect(type(data.stats.byGrade)).toBe("table")
		t.expect(next(data.stats.byGrade)).toBe(nil)
		t.expect(data.stats.freed).toBe(9)
		t.expect(type(Template.stats.byGrade)).toBe("table")
		-- invalid values are reported, a missing one (the migration of older pets) is not
		for _, field in
			{ "pets[zero].sk", "pets[ten].sk", "pets[frac].sk", "pets[nan].sk", "pets[str].sk", `album[{B}].b` }
		do
			if not has(repaired, field) then
				error(`{field} not reported as repaired`)
			end
		end
		t.expect(has(repaired, "pets[none].sk")).toBe(false)
		-- a second load changes nothing and repairs nothing
		Migrate.run(data)
		local again = Migrate.sanitize(data)
		t.expect(#again).toBe(0)
		t.expect(data.pets.none.sk).toBe(4)
		t.expect(data.album[D].b).toBe(7)
		-- byGrade garbage: only keys "1".."9" with whole counts >= 0 stay
		data.stats.byGrade =
			{ ["1"] = 3, ["10"] = 1, ["2"] = -1, ["3"] = 1.5, ["05"] = 2, ["4"] = NAN, ["6"] = "2", [5] = 1 } :: any
		Migrate.sanitize(data)
		t.expect(data.stats.byGrade["1"]).toBe(3)
		t.expect(count(data.stats.byGrade)).toBe(1)
		data.stats.byGrade = "lots"
		t.expect(has(Migrate.sanitize(data), "stats.byGrade")).toBe(true)
		t.expect(type(data.stats.byGrade)).toBe("table")
		-- v0 / v1 saves (no grades anywhere) come out with C+ pets
		local v0: any = { coins = 1, pets = { { sp = A, sz = 1, lk = false, bd = false, src = "thaw", at = 1 } } }
		Migrate.run(v0)
		Migrate.sanitize(v0)
		for _, r in v0.pets do
			t.expect(r.sk).toBe(4)
		end
		-- malformed shapes never throw (a throw would kick the player instead of loading, R17), and a
		-- newer save is still refused: PlayerData rejects it and never creates a profile
		for _, shape in
			{
				{ pets = { x = { sp = A, sk = {} } }, album = { [A] = "entry" }, stats = { byGrade = 7 } },
				{ album = 5, stats = "s" },
				{ pets = { x = { sp = 3 } }, album = { [A] = { b = math.huge } } },
			} :: { any }
		do
			local ok, err = pcall(SparkLogic.repairProfile, shape)
			if not ok then
				error(`repairProfile threw: {err}`)
			end
		end
		t.expect((Migrate.supported({ version = Migrate.CURRENT + 1 }))).toBe(false)
	end)

	t.test("QLT-01-AC5 unit: evolution keeps the largest size and the best grade of the three", function()
		local sp = speciesOf("common")
		local function fixture(): any
			return {
				pets = { D = rec("D", sp, 1.0, 2), B = rec("B", sp, 1.1, 6), Cp = rec("Cp", sp, 1.2, 5) },
				exhibit = {},
				followers = {},
			}
		end
		for _, order in { { "D", "B", "Cp" }, { "Cp", "D", "B" }, { "B", "Cp", "D" } } do
			local plan, why = PetLogic.planEvolve(fixture(), order)
			t.expect(why).toBe(nil)
			t.expect(plan.result.stars).toBe(2)
			t.expect(plan.result.sz).toBe(1.2)
			t.expect(plan.result.sk).toBe(6) -- B
		end
		-- the grade is not part of the match: different grades evolve together
		t.expect(PetLogic.evolveKey(rec("a", sp, 1, 1))).toBe(PetLogic.evolveKey(rec("b", sp, 1, 9)))
		-- inputs saved without a grade count as C (as after a load; rev 170), in any position
		for _, missing in { "D", "B", "Cp" } do
			local old = fixture()
			old.pets.B.sk = 4 -- C
			old.pets.Cp.sk = 2 -- D
			old.pets.D.sk = 1 -- F
			old.pets[missing].sk = nil
			t.expect(PetLogic.planEvolve(old, { "D", "B", "Cp" }).result.sk).toBe(4)
		end
		-- the result's income: x2 for the star, times the kept grade's factor
		local species = PetsConfig.byId[sp]
		local plan = PetLogic.planEvolve(fixture(), { "D", "B", "Cp" })
		local before = EconomyLogic.petIncome({ sp = sp, sz = 1.2, va = "normal", stars = 1 }, species)
		t.expect(near(EconomyLogic.petIncome(plan.result, species), before * 2 * 1.07, 1e-9)).toBe(true)
	end)

	t.test("QLT-01 unit: the pen descriptor carries the grade; pen income = the record's income", function()
		-- rev 51: the fifth field (the season stamp until then) stays empty; a saved `st` is not sent
		local r = { sp = "birch_fawn", sz = 1.37, va = "golden", stars = 3, st = "s1", sk = 8 }
		local desc = ExhibitLogic.descriptor(r :: any)
		t.expect(desc).toBe("birch_fawn:1.37:golden:3::8")
		local d = ExhibitLogic.parseDescriptor(desc)
		t.expect(d.sk).toBe(8)
		t.expect(d.st).toBe(nil)
		-- an old descriptor with a stamp still parses (the stamp is ignored, the grade kept)
		local old = ExhibitLogic.parseDescriptor("birch_fawn:1.37:golden:3:s1:8")
		t.expect(old.sk).toBe(8)
		t.expect(old.st).toBe(nil)
		local species = PetsConfig.byId[speciesOf("common")]
		t.expect(near(EconomyLogic.petIncome(d, species), EconomyLogic.petIncome(r :: any, species))).toBe(true)
		-- records and descriptors without a grade keep the old form
		t.expect(ExhibitLogic.descriptor({ sp = "moss_bun", sz = 2, va = "frost", stars = 2 }))
			.toBe("moss_bun:2:frost:2:")
		t.expect(ExhibitLogic.parseDescriptor("moss_bun:2:frost:2:").sk).toBe(nil)
		for _, bad in
			{ "x:1:normal:1::0", "x:1:normal:1::10", "x:1:normal:1::4.5", "x:1:normal:1::nan", "x:1:normal:1::C" }
		do
			t.expect(ExhibitLogic.parseDescriptor(bad).sk).toBe(nil)
		end
		local text = ExhibitLogic.encodeShow({ ["1"] = "a" }, { a = r }, 4)
		t.expect(ExhibitLogic.decodeShow(text)[1]).toBe(desc)
	end)

	t.test("QLT-01-AC3 engine: grades from spawn, kept through catch, re-freeze, expiry, contest and QA", function()
		local p = livePlayer(t)
		local Server = ServerScriptService.Server
		local Ice = require(Server.Systems.Ice) :: any
		local Catch = require(Server.Systems.Catch) :: any
		local Rewards = require(Server.Systems.Rewards) :: any
		local Movement = require(Server.Systems.Movement) :: any
		local Pets = require(Server.Systems.Pets) :: any
		local Sync = require(Server.Systems.Sync) :: any
		local Exhibit = require(Server.Systems.Exhibit) :: any
		local Wallet = require(Server.Systems.Wallet) :: any
		local PlayerData = require(Server.Data.PlayerData) :: any
		local CatchLogic = require(Shared.Logic.CatchLogic) :: any
		local Net = require(Shared.Net) :: any
		local profile = PlayerData.get(p)
		local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
		t.expect(profile ~= nil and root ~= nil).toBe(true)
		local hrp = root :: BasePart
		local home = hrp.CFrame
		PlayerData.markQA(p)
		local saved = {
			pets = PlayerData.deepCopy(profile.pets),
			exhibit = PlayerData.deepCopy(profile.exhibit),
			followers = table.clone(profile.followers),
			followSlots = profile.followSlots,
			album = PlayerData.deepCopy(profile.album),
			stats = PlayerData.deepCopy(profile.stats),
			coins = profile.coins,
		}
		local made = {}
		local function waitFor(cond: () -> boolean, timeout: number): boolean
			local deadline = os.clock() + timeout
			while os.clock() < deadline do
				if cond() then
					return true
				end
				task.wait(0.05)
			end
			return cond()
		end
		local ok, err = pcall(function()
			t.expect(Pets.hasRoom(p, 6)).toBe(true)
			-- every zone block on view has a grade from spawn; rev 45: the block shows it only when
			-- SparkDisplay.SHOW_ON_BLOCK (off: the grade stays server-side until the catch)
			local zoneBlocks = 0
			local shown = SparkDisplay.SHOW_ON_BLOCK
			for _, b in Ice.all() do
				if b.kind == "biome" and not b.cracked then
					zoneBlocks += 1
					local want = if shown then b.roll.sk else nil
					if not SparkLogic.isGrade(b.roll.sk) or b.part:GetAttribute("Spark") ~= want then
						error(
							`zone block {b.id}: sk {tostring(b.roll.sk)}, attribute {tostring(
								b.part:GetAttribute("Spark")
							)}`
						)
					end
				end
			end
			t.expect(zoneBlocks > 0).toBe(true)

			local starter = Biomes.starter
			local spot = CFrame.new(starter.origin + Vector3.new(0, 4, 0))
			hrp.CFrame = spot
			Movement.reset(p)
			local function block(tag: string, offset: Vector3, roll: any?): any
				local r = roll or IceLogic.rollClass(starter.id, "small", Random.new(#made + 41), os.time())
				local b = Ice.spawnBlock(
					starter.id,
					"qa",
					r,
					spot * CFrame.new(offset) * CFrame.new(0, -3, 0),
					`qa{p.UserId}#spark{tag}`,
					p
				)
				table.insert(made, b)
				return b
			end
			local function refrozenOf(prize: any): any
				for _, b in Ice.all() do
					if b.prize == prize and not b.cracked then
						return b
					end
				end
				return nil
			end
			local function giveUp(prize: any): any
				local run = Catch.runFor(p)
				t.expect(run ~= nil and run.prize == prize).toBe(true)
				run.r.pos = hrp.Position + Vector3.new(30, 0, 0)
				run.giveUpFor = CatchLogic.REFREEZE_OUT + 1
				t.expect(waitFor(function()
					return prize.state == "refrozen" and refrozenOf(prize) ~= nil
				end, 3)).toBe(true)
				local b = refrozenOf(prize)
				table.insert(made, b)
				return b
			end

			-- a roll without a grade gets one at spawn; the caller's roll is not changed
			local plain = IceLogic.rollClass(starter.id, "small", Random.new(5), os.time())
			local a = block("a", Vector3.new(0, 0, -10), plain)
			t.expect(plain.sk).toBe(nil)
			t.expect(SparkLogic.isGrade(a.roll.sk)).toBe(true)
			t.expect(a.part:GetAttribute("Spark")).toBe(if SparkDisplay.SHOW_ON_BLOCK then a.roll.sk else nil)
			-- a roll with a grade keeps it (the re-freeze path)
			local fixed = table.clone(plain)
			fixed.sk = 9
			local s9 = block("s9", Vector3.new(14, 0, -10), fixed)
			t.expect(s9.roll.sk).toBe(9)
			t.expect(s9.part:GetAttribute("Spark")).toBe(if SparkDisplay.SHOW_ON_BLOCK then 9 else nil)

			-- contested: a reservation with progress that is released and reset keeps the grade
			local skA = a.roll.sk
			a.reservedBy = p
			a.part:SetAttribute("Progress", 0.5) -- rev 69: the melt lives in a.melt from TraceBegin
			Ice.releaseFor(p)
			t.expect(a.reservedBy).toBe(nil)
			t.expect(a.roll.sk).toBe(skA)
			t.expect(a.part:GetAttribute("Spark")).toBe(if SparkDisplay.SHOW_ON_BLOCK then skA else nil)
			-- forged grade arguments through the remote handlers change nothing
			Ice.handlers.begin(p, a.id, 9)
			Ice.handlers.update(p, a.id, 1, 1, 0.05, {}, 9)
			Ice.releaseFor(p)
			t.expect(a.roll.sk).toBe(skA)
			t.expect(a.part:GetAttribute("Spark")).toBe(if SparkDisplay.SHOW_ON_BLOCK then skA else nil)

			-- caught: the pet has its prize's grade
			local okA, whyA, prizeA = Ice.crack(p, a, nil, "catch")
			t.expect(okA).toBe(true)
			t.expect(whyA).toBe(nil)
			t.expect(prizeA.roll.sk).toBe(skA)
			local runA = Catch.runFor(p)
			hrp.CFrame = CFrame.new(runA.r.pos + Vector3.new(0, 3, 0))
			Movement.reset(p)
			runA.ring = 0.999
			t.expect(waitFor(function()
				return prizeA.state == "granted"
			end, 3)).toBe(true)
			t.expect(prizeA.record.sk).toBe(skA)
			t.expect(profile.pets[prizeA.record.id].sk).toBe(skA)
			hrp.CFrame = spot
			Movement.reset(p)

			-- got away: the re-frozen block shows and keeps the same grade; thawed again, the pet has it
			local c = block("c", Vector3.new(-14, 0, -10))
			local skC = c.roll.sk
			local okC, _, prizeC = Ice.crack(p, c, nil, "catch")
			t.expect(okC).toBe(true)
			local frozenC = giveUp(prizeC)
			t.expect(frozenC.kind).toBe("refrozen")
			t.expect(frozenC.roll.sk).toBe(skC)
			t.expect(frozenC.part:GetAttribute("Spark")).toBe(if SparkDisplay.SHOW_ON_BLOCK then skC else nil)
			t.expect(prizeC.roll.sk).toBe(skC)
			local okC2, _, prizeC2 = Ice.crack(p, frozenC, nil, "instant")
			t.expect(okC2).toBe(true)
			t.expect(prizeC2).toBe(prizeC) -- the same prize, never a new roll (R20)
			t.expect(prizeC.state).toBe("granted")
			t.expect(prizeC.record.sk).toBe(skC)

			-- got away and left for 90 s: discarded with its grade unchanged, never granted
			local d = block("d", Vector3.new(0, 0, -24))
			local skD = d.roll.sk
			local okD, _, prizeD = Ice.crack(p, d, nil, "catch")
			t.expect(okD).toBe(true)
			local frozenD = giveUp(prizeD)
			t.expect(frozenD.roll.sk).toBe(skD)
			frozenD.expires = os.clock() - 1
			t.expect(waitFor(function()
				return prizeD.state == "discarded"
			end, 2.5)).toBe(true)
			t.expect(prizeD.roll.sk).toBe(skD)
			t.expect((Rewards.grant(prizeD))).toBe(false)

			-- a crack from another source keeps the block's grade; since rev 128 no crack makes a bound pet
			local e = block("e", Vector3.new(-14, 0, -24))
			local okE, _, prizeE = Ice.crack(p, e, "qa", "instant")
			t.expect(okE).toBe(true)
			t.expect(prizeE.record.sk).toBe(e.roll.sk)
			t.expect(prizeE.record.bd).toBe(false)
			t.expect(prizeE.record.src).toBe("qa")

			-- no remote takes a grade: a forged lock value is refused and the record keeps its grade
			local mine = prizeA.record
			t.expect((Pets.handleAction(p, "lock", mine.id, 9))).toBe(false)
			t.expect((Pets.handleAction(p, "follow", mine.id, 9))).toBe(false)
			t.expect(mine.sk).toBe(skA)
			-- whole words of the CamelCase remote names (so "BuyUpgrade" is not "grade")
			local FORBIDDEN = { spark = true, grade = true, sk = true }
			for _, list in { Net.EVENTS, Net.UNRELIABLE, Net.FUNCTIONS } do
				for _, name in list do
					for word in string.gmatch(name, "%u+%l*") do
						if FORBIDDEN[string.lower(word)] then
							error(`remote {name} looks like it carries a grade`)
						end
					end
				end
			end
		end)
		local left = Catch.runFor(p)
		if left then
			left.ring = 0
			left.outFor = 999
			task.wait(CatchLogic.FREEZE + 0.4)
		end
		for _, b in Ice.all() do
			if b.owner == p and (b.kind == "refrozen" or string.find(b.id, "#spark", 1, true)) then
				if b.prize then
					Rewards.discard(b.prize, "test cleanup")
				end
				Ice.remove(b)
			end
		end
		for _, b in made do
			if Ice.get(b.id) then
				Ice.remove(b)
			end
		end
		Ice.releaseFor(p)
		profile.pets = saved.pets
		profile.exhibit = saved.exhibit
		profile.followers = saved.followers
		profile.followSlots = saved.followSlots
		profile.album = saved.album
		profile.stats = saved.stats
		Wallet.setForQA(p, saved.coins)
		Sync.petsFull(p)
		Sync.markDirty(p)
		Exhibit.refresh(p)
		hrp.CFrame = home
		Movement.reset(p)
		if not ok then
			error(err, 0)
		end
	end)

	t.test("QLT-01-AC5 engine: QA grade grant, PetEvolve keeps B, album best and byGrade on every catch", function()
		local p = livePlayer(t)
		local Server = ServerScriptService.Server
		local Pets = require(Server.Systems.Pets) :: any
		local Rewards = require(Server.Systems.Rewards) :: any
		local QA = require(Server.Systems.QA) :: any
		local Sync = require(Server.Systems.Sync) :: any
		local Exhibit = require(Server.Systems.Exhibit) :: any
		local Wallet = require(Server.Systems.Wallet) :: any
		local Perks = require(Server.Systems.Perks) :: any
		local PlayerData = require(Server.Data.PlayerData) :: any
		local Analytics = require(Server.Analytics) :: any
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
			coins = profile.coins,
		}
		local events: { { name: string, value: number, fields: any } } = {}
		Analytics.setBackend({
			onboarding = function()
				return true
			end,
			economy = function() end,
			custom = function(_player, name, value, fields)
				table.insert(events, { name = name, value = value, fields = fields })
			end,
		})
		local function named(name: string): { any }
			local out = {}
			for _, e in events do
				if e.name == name then
					table.insert(out, e)
				end
			end
			return out
		end
		local ok, err = pcall(function()
			t.expect(Pets.hasRoom(p, 8)).toBe(true)
			local sp = speciesOf("common")
			-- the QA grant takes a grade (Studio only, allowlist); anything but 1..9 is refused
			local function grant(sz: number, grade: number): any
				local id = QA.run("grantPet", p.UserId, sp, sz, "normal", 1, grade)
				t.expect(type(id)).toBe("string")
				return profile.pets[id]
			end
			local d, b, cp = grant(1.0, 2), grant(1.1, 6), grant(1.2, 5)
			t.expect(d.sk).toBe(2)
			t.expect(b.sk).toBe(6)
			t.expect(cp.sk).toBe(5)
			for _, bad in { 0, 10, 4.5, NAN, "7" } :: { any } do
				t.expect(QA.run("grantPet", p.UserId, sp, 1, "normal", 1, bad)).toBe(nil)
			end
			t.expect(profile.pets[QA.run("grantPet", p.UserId, sp, 1, "normal", 1)].sk).toBe(4) -- no grade: C (rev 170)
			t.expect(QA.allowed(false, p.UserId)).toBe(false) -- outside Studio there is no QA at all
			t.expect(QA.call(false, "grantPet", p.UserId, sp, 1, "normal", 1, 9)).toBe("refused")

			-- PetEvolve: D, B and C+ at 1.0, 1.1 and 1.2 -> one star higher, size 1.2, grade B
			local okE, whyE, evolved = Pets.evolve(p, { d.id, b.id, cp.id })
			t.expect(okE).toBe(true)
			t.expect(whyE).toBe(nil)
			t.expect(evolved.stars).toBe(2)
			t.expect(evolved.sz).toBe(1.2)
			t.expect(evolved.sk).toBe(6)

			-- catches with known grades: album best and stats.byGrade update on every catch
			local catchSp = speciesOf("uncommon")
			local entry0 = profile.album[catchSp]
			local best0 = if entry0 and SparkLogic.isGrade(entry0.b) then entry0.b else 0
			local function byGrade(g: number): number
				return profile.stats.byGrade[tostring(g)] or 0
			end
			local function catch(sk: number): any
				local roll = { sp = catchSp, rarity = "uncommon", sz = 1, va = "normal", sk = sk }
				local prize = Rewards.create(p, roll, "thaw")
				local n0 = byGrade(sk)
				local coins = Rewards.coinsFor(prize)
				local species = PetsConfig.byId[catchSp]
				local want = math.floor(
					EconomyLogic.thawCoins({ sp = catchSp, sz = 1, va = "normal", stars = 1, sk = sk }, species)
						* EconomyLogic.coinMult(Perks.get(p), 0)
				)
				t.expect(coins).toBe(want) -- catch Coins carry the grade's factor
				local okG, whyG, outcome = Rewards.grant(prize)
				t.expect(okG).toBe(true)
				t.expect(whyG).toBe(nil)
				t.expect(outcome.record.sk).toBe(sk)
				t.expect(byGrade(sk)).toBe(n0 + 1)
				return outcome.record
			end
			local low = catch(3)
			t.expect(profile.album[catchSp].b).toBe(math.max(best0, 3))
			local top = catch(8)
			t.expect(profile.album[catchSp].b).toBe(math.max(best0, 8))
			catch(1)
			t.expect(profile.album[catchSp].b).toBe(math.max(best0, 8))
			-- SparkBest logs when a species best beats an earlier one, with the grade as its value
			local logged = named("SparkBest")
			if best0 < 8 then
				t.expect(#logged >= 1).toBe(true)
				t.expect(logged[#logged].value).toBe(8)
			end
			local caught = named("PetCaught")
			-- PetCaught carries the grade's letter as its second field (Analytics maps fields to CustomField01..03)
			t.expect(caught[#caught].fields[Enum.AnalyticsCustomFieldKeys.CustomField02.Name]).toBe("F")

			-- the best never goes down: release the S pet and trade (remove) the C- pet
			for slot, id in profile.exhibit do
				if id == top.id or id == low.id then
					profile.exhibit[slot] = nil
				end
			end
			local at = table.find(profile.followers, top.id)
			if at then
				table.remove(profile.followers, at)
			end
			local okR = Pets.release(p, { top.id })
			t.expect(okR).toBe(true)
			t.expect(profile.pets[top.id]).toBe(nil)
			Pets.remove(p, low.id)
			t.expect(profile.album[catchSp].b).toBe(math.max(best0, 8))
		end)
		Analytics.setBackend(nil)
		profile.pets = saved.pets
		profile.exhibit = saved.exhibit
		profile.followers = saved.followers
		profile.followSlots = saved.followSlots
		profile.album = saved.album
		profile.stats = saved.stats
		Wallet.setForQA(p, saved.coins)
		Sync.petsFull(p)
		Sync.markDirty(p)
		Exhibit.refresh(p)
		if not ok then
			error(err, 0)
		end
	end)
end
