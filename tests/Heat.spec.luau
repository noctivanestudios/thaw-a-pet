--!strict
-- Heat (GAME_SPEC R18 and §3 Heat, spec rev 90; owner 2026-12-05): Heat = floor(heater heat x (1 +
-- bonus)), the bonus from Heat talents on show, Heat huddles while following and Bestiary research,
-- capped. The pure parts: Logic/HeatLogic, the `heat` kind in Logic/BonusLogic, the R18 gate and R14
-- melt with a bonus (Logic/IceLogic), the badge, the Bestiary header and the heater-skip rule. The
-- server's Systems/Heat is covered by tests/PetMetaEngine.spec (Studio Play). Runs offline:
-- lune run tools/sim/run_specs.luau Heat.spec

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Biomes = require(Shared.Config.Biomes) :: any
local EconomyData = require(Shared.Config.EconomyData) :: any
local IceClasses = require(Shared.Config.IceClasses) :: any
local Pets = require(Shared.Config.Pets) :: any
local Talents = require(Shared.Config.Talents) :: any
local UiText = require(Shared.Config.UiText) :: any
local AlbumLogic = require(Shared.Logic.AlbumLogic) :: any
local BonusLogic = require(Shared.Logic.BonusLogic) :: any
local BonusText = require(Shared.Logic.BonusText) :: any
local HeatLogic = require(Shared.Logic.HeatLogic) :: any
local IceLogic = require(Shared.Logic.IceLogic) :: any
local IceSpawnLogic = require(Shared.Logic.IceSpawnLogic) :: any
local ThawAssist = require(Shared.Logic.ThawAssist) :: any
local Huddles =
	require(ServerScriptService:WaitForChild("Server"):WaitForChild("PetMeta"):WaitForChild("Huddles")) :: any

local function close(a: number, b: number): boolean
	return math.abs(a - b) < 1e-9
end

local function rec(sp: string, stars: number?): any
	return { sp = sp, sz = 1, va = "normal", stars = stars or 1, sk = 5, lk = false, bd = false }
end

local function profile(pets: { [string]: any }, exhibit: { [string]: string }?, followers: { string }?): any
	local album = {}
	for _, r in pets do
		album[r.sp] = { d = true, v = { base = true } }
	end
	return {
		pets = pets,
		exhibit = exhibit or {},
		followers = followers or {},
		followSlots = 5,
		album = album,
		huddles = {},
	}
end

local function compute(p: any, offered: { [string]: boolean }?): any
	return BonusLogic.compute(p, { huddles = Huddles.list, active = 4, offered = offered })
end

local function find(mods: { any }, id: string): any
	for _, m in mods do
		if m.id == id then
			return m
		end
	end
	return nil
end

return function(t: any)
	t.test("rev 90 Heat formula: floor(heater heat x (1 + bonus)), research +5% a level, one cap", function()
		t.expect(HeatLogic.CAP).toBe(EconomyData.heat.cap)
		t.expect(HeatLogic.CAP < 2).toBe(true) -- below +200 %: no heater skipped (see the G6 test below)
		t.expect(HeatLogic.effective(1, 0)).toBe(10)
		t.expect(HeatLogic.effective(2, 0.15)).toBe(34) -- floor(30 x 1.15)
		t.expect(HeatLogic.effective(2, 0.5)).toBe(45)
		t.expect(HeatLogic.effective(12, 0)).toBe(3000000)
		-- the bonus is clamped to 0..cap; anything odd counts as no bonus
		t.expect(HeatLogic.effective(1, 5)).toBe(math.floor(10 * (1 + HeatLogic.CAP)))
		t.expect(HeatLogic.effective(1, -1)).toBe(10)
		t.expect(HeatLogic.effective(1, 0 / 0)).toBe(10)
		t.expect(HeatLogic.effective(0 / 0, 0)).toBe(10)
		-- research: EconomyData heat.research a level, 0..4
		for level = 0, 4 do
			t.expect(close(HeatLogic.research(level), level * EconomyData.heat.research)).toBe(true)
		end
		t.expect(close(HeatLogic.research(9), 4 * EconomyData.heat.research)).toBe(true)
		t.expect(HeatLogic.research(-3)).toBe(0)
		t.expect(HeatLogic.research(0 / 0)).toBe(0)
		t.expect(HeatLogic.research(nil)).toBe(0)
		-- pets + research, one cap
		t.expect(close(HeatLogic.bonus(0.3, 2), 0.3 + 2 * EconomyData.heat.research)).toBe(true)
		t.expect(HeatLogic.bonus(5, 4)).toBe(HeatLogic.CAP)
		t.expect(HeatLogic.bonus(0 / 0, 0)).toBe(0)
		t.expect(HeatLogic.bonus(-1, 0)).toBe(0)
		-- the client reads the server's number, the heater's heat before the first snapshot carries it
		t.expect(HeatLogic.fromState({ heat = 34, heater = 2 })).toBe(34)
		t.expect(HeatLogic.fromState({ heater = 3 })).toBe(100)
		t.expect(HeatLogic.fromState({ heat = 0 / 0, heater = 2 })).toBe(30)
		t.expect(HeatLogic.fromState(nil)).toBe(10)
		t.expect(close(HeatLogic.bonusFromState({ heatBonus = 0.25 }), 0.25)).toBe(true)
		t.expect(HeatLogic.bonusFromState({ heatBonus = 9 })).toBe(HeatLogic.CAP)
		t.expect(HeatLogic.bonusFromState({})).toBe(0)
	end)

	t.test("early Heat synergies use pets that can spawn in Small ice by their own zone", function()
		for id, zone in { pondPals = "birch", quarryLookouts = "amber", warmCurrents = "coral", pineCampfire = "pine" } do
			local def = Huddles.byId[id]
			local weights = IceLogic.classWeights(zone, "small")
			for _, sp in def.members do
				local species = Pets.listed(sp)
				t.expect(species.biome).toBe(zone)
				t.expect(species.conditions == nil).toBe(true)
				t.expect(IceLogic.holds("small", sp)).toBe(true)
				t.expect((weights[species.rarity] or 0) > 0).toBe(true)
			end
			if def.place == "follow" then
				local slots = EconomyData.follow.free
				for _, unlock in EconomyData.follow.zones do
					if Biomes.byId[unlock].index <= math.max(2, Biomes.byId[zone].index) then
						slots += 1
					end
				end
				t.expect(#def.members <= slots).toBe(true)
			else
				t.expect(#def.members <= EconomyData.slots.free).toBe(true)
			end
		end
	end)

	t.test("Pine Epic Titan ice opens with Plasma and two early synergies", function()
		local p = profile({
			stripefin = rec("stripefin"),
			jelly = rec("bubble_jelly"),
			seahorse = rec("coral_seahorse"),
			slime = rec("sap_slime"),
			beetle = rec("firefly_beetle"),
			marten = rec("pine_marten"),
			frog = rec("puddlehop"),
			newt = rec("lilynewt"),
		}, { ["1"] = "stripefin", ["2"] = "jelly", ["3"] = "seahorse" }, { "slime", "beetle", "marten" })
		p.followSlots = 3
		local stats = compute(p)
		t.expect(close(stats.totals.heat, 0.5)).toBe(true)
		t.expect((IceLogic.classWeights("pine", "titan").epic or 0) > 0).toBe(true)
		local large = IceLogic.requiredHeat("pine", "large")
		local titan = IceLogic.requiredHeat("pine", "titan")
		local core = IceLogic.requiredHeat("pine", "core")
		local heat = HeatLogic.bonus(stats.totals.heat, 0)
		t.expect(HeatLogic.effective(5, heat)).toBe(large)
		t.expect(HeatLogic.effective(6, heat)).toBe(titan)
		t.expect(HeatLogic.effective(7, heat)).toBe(core)
		t.expect(HeatLogic.effective(6, HeatLogic.CAP) < core).toBe(true)
		t.expect(HeatLogic.effective(6, 0) < titan).toBe(true)

		p.followers = { "frog", "newt" }
		p.followSlots = 2
		local pond = compute(p)
		t.expect(close(pond.totals.heat, 0.4)).toBe(true)
		t.expect(HeatLogic.effective(6, HeatLogic.bonus(pond.totals.heat, 2))).toBe(titan)
	end)

	t.test("rev 90 Heat sources: talents on show, huddles while following, caps, never a modifier", function()
		t.expect(table.find(Talents.KINDS, "heat") ~= nil).toBe(true)
		t.expect(BonusLogic.step("heat")).toBe(EconomyData.talents.steps.heat)
		t.expect(BonusLogic.cap("heat")).toBe(EconomyData.talents.caps.heat)
		t.expect(EconomyData.talents.caps.heat <= HeatLogic.CAP).toBe(true)
		-- a Heat talent counts on show only (Anvil Bull, Mythic: 3 units x 5 %)
		t.expect(Talents.kindOf("anvil_bull")).toBe("heat")
		local stored = compute(profile({ b = rec("anvil_bull") }))
		t.expect(stored.totals.heat).toBe(0)
		local shown = compute(profile({ b = rec("anvil_bull") }, { ["1"] = "b" }))
		t.expect(close(shown.totals.heat, 0.15)).toBe(true)
		t.expect(shown.lines.b.k).toBe("heat")
		t.expect(shown.lines.b.st).toBe("on")
		-- stars scale it; one copy per species counts
		local two = compute(profile({ b = rec("anvil_bull", 5), c = rec("anvil_bull") }, { ["1"] = "b", ["2"] = "c" }))
		t.expect(close(two.totals.heat, 0.3)).toBe(true)
		-- an offered pet counts for nothing (R36)
		local offered = compute(profile({ b = rec("anvil_bull") }, { ["1"] = "b" }), { b = true })
		t.expect(offered.totals.heat).toBe(0)
		-- a Heat huddle counts while every member is in its place (spec rev 129): Burrow Buddies is a base
		-- huddle, so on show, not following (3 units x 5 %)
		t.expect(Huddles.byId.burrowBuddies.kind).toBe("heat")
		t.expect(Huddles.byId.burrowBuddies.place).toBe("base")
		local pals = { a = rec("moss_bun"), c = rec("acorn_squeak") }
		t.expect(compute(profile(pals, {}, { "a", "c" })).totals.heat).toBe(0)
		local shownPals = compute(profile(pals, { ["1"] = "a", ["2"] = "c" }))
		t.expect(close(shownPals.totals.heat, 0.15)).toBe(true)
		-- Skyfire is a follow huddle: following counts, on show does not
		t.expect(Huddles.byId.skyfire.place).toBe("follow")
		-- talents and huddles add, then the kind's cap (Skyfire 8 units following + Hearth Kin 7 units on
		-- show + a talent; 5 active slots)
		local many = profile({
			g = rec("cinder_griffin"),
			d = rec("obsidian_drake"),
			p = rec("solar_phoenix"),
			e1 = rec("ember_salamander"),
			e2 = rec("cinder_chick"),
			e3 = rec("coal_piglet"),
			e4 = rec("spark_gecko"),
			r = rec("ember_ram", 5),
		}, { ["1"] = "r", ["2"] = "e1", ["3"] = "e2", ["4"] = "e3", ["5"] = "e4" }, { "g", "d", "p" })
		local capped = BonusLogic.compute(many, { huddles = Huddles.list, active = 5 })
		t.expect(#capped.huddles).toBe(2)
		t.expect(capped.sums.heat > EconomyData.talents.caps.heat).toBe(true)
		t.expect(capped.totals.heat).toBe(EconomyData.talents.caps.heat)
		t.expect(capped.lines.r.st).toBe("max")
		-- Heat is never a stat modifier: it is the player's Heat (Systems/Heat), not a speed
		t.expect(find(BonusLogic.modifiers(capped, 0), "pet.heat")).toBe(nil)
		for _, m in BonusLogic.modifiers(capped, 0) do
			t.expect(string.find(m.id, "heat", 1, true)).toBe(nil)
		end
	end)

	t.test("rev 90 R18 with bonus Heat: thawable at the need, slower than full speed; refused below", function()
		local birch = Biomes.starter.id
		local need = IceLogic.requiredHeat(birch, "medium") -- 15
		t.expect(need).toBe(15)
		local full = IceLogic.fullHeat("medium", need) -- 30, the Heat Gun
		local function thaw(heat: number): any
			return IceLogic.thaw({
				rarity = "common",
				seed = 7,
				cls = "medium",
				biome = birch,
				need = need,
				heat = heat,
				speed = 1,
				width = 1,
				assist = ThawAssist.player({}),
				face = Vector2.new(4, 4),
			})
		end
		-- the Pocket Heater (10) alone: refused; with +50 % (15): thawable, at (15 / 30)^0.6 speed
		local plain = HeatLogic.effective(1, 0)
		t.expect(plain < need).toBe(true)
		t.expect(thaw(plain).melt).toBe(0)
		t.expect(thaw(plain).need).toBe(math.huge)
		local boosted = HeatLogic.effective(1, 0.5)
		t.expect(boosted).toBe(need)
		t.expect(close(thaw(boosted).melt, (need / full) ^ EconomyData.thaw.exponent)).toBe(true)
		-- the Heat Gun without a bonus thaws it in its class time, as before rev 90
		t.expect(close(thaw(full).melt, 1)).toBe(true)
		-- the power-ratio ease compares Heat with the full-speed heat, as before rev 90 with the heater
		t.expect(thaw(full).complexity).toBe(1)
	end)

	t.test("rev 124 R14: Heat above the full-speed heat adds no speed; Thaw Speed and boosts do", function()
		local EconomyLogic = require(Shared.Logic.EconomyLogic) :: any
		local birch = Biomes.starter.id
		for _, cls in { "small", "medium", "large", "titan", "core" } do
			local need = IceLogic.requiredHeat(birch, cls)
			local full = IceLogic.fullHeat(cls, need)
			local atFull = EconomyLogic.thawTimeAt(cls, need, full, 1, 1, "common")
			t.expect(close(atFull, EconomyLogic.baseSeconds(cls, "common"))).toBe(true)
			-- x2, x10 and the top heater on zone 1 ice: the class time, not shorter (was down to the 0.6 s floor)
			for _, p in { 2, 10, 3e5 } do
				t.expect(close(EconomyLogic.thawTimeAt(cls, need, full * p, 1, 1, "common"), atFull)).toBe(true)
				t.expect(close(EconomyLogic.meltSpeed(need, full * p, 1, nil, full), 1)).toBe(true)
			end
			-- below the full-speed heat the slow-down stays
			if need < full then
				local slow = EconomyLogic.thawTimeAt(cls, need, need, 1, 1, "common")
				t.expect(close(slow, atFull * (full / need) ^ EconomyData.thaw.exponent)).toBe(true)
			end
			-- speed (boosts, mode, weather) and Thaw Speed (narrower lines) still shorten it
			t.expect(
				close(
					EconomyLogic.thawTimeAt(cls, need, full * 10, 4, 1, "common"),
					math.max(atFull / 4, EconomyData.thaw.minSeconds)
				)
			).toBe(true)
			t.expect(close(EconomyLogic.thawTimeAt(cls, need, full * 10, 1, 1 / 1.8, "common"), atFull / 1.8))
				.toBe(true)
		end
		-- the same through IceLogic.thaw (server and client prediction): melt 1 at x10 Heat, ease still on
		local need = IceLogic.requiredHeat(birch, "medium")
		local full = IceLogic.fullHeat("medium", need)
		local strong = IceLogic.thaw({
			rarity = "common",
			seed = 7,
			cls = "medium",
			biome = birch,
			need = need,
			heat = full * 10,
			speed = 1,
			width = 1,
			assist = ThawAssist.player({}),
			face = Vector2.new(4, 4),
		})
		t.expect(close(strong.melt, 1)).toBe(true)
		t.expect(strong.complexity < 1).toBe(true) -- P = 10: the strong-player ease (from P = 4) stays
		t.expect(UiText.upgrades.heaterFaster).toBe(nil) -- no "Thaws every block faster" text
	end)

	t.test("rev 90 G6 heater kept: at the cap no zone opens without its heater, a class at most one early", function()
		local maxHeat = function(tier: number): number
			return HeatLogic.effective(tier, HeatLogic.CAP)
		end
		local function firstTier(need: number, bonus: number): number?
			for tier = 1, #EconomyData.heaters do
				if HeatLogic.effective(tier, bonus) >= need then
					return tier
				end
			end
			return nil
		end
		for k, b in Biomes.list do
			-- zone k's Small needs heater k even with every bonus at its cap
			if k > 1 then
				t.expect(maxHeat(k - 1) < IceLogic.requiredHeat(b.id, "small")).toBe(true)
			end
			t.expect(firstTier(IceLogic.requiredHeat(b.id, "small"), HeatLogic.CAP)).toBe(k)
			for _, cls in IceClasses.list do
				if IceSpawnLogic.cap(b.id, cls.id) ~= 0 then
					local need = IceLogic.requiredHeat(b.id, cls.id)
					local plain = firstTier(need, 0)
					local capped = firstTier(need, HeatLogic.CAP)
					-- without a bonus the rev 89 heater (need = the class heat then)
					t.expect(plain).toBe(IceLogic.heaterFor(IceLogic.fullHeat(cls.id, need)))
					if plain and capped then
						t.expect(plain - capped <= 1).toBe(true)
					end
				end
			end
		end
	end)

	t.test("rev 90 texts: badge 'Needs N Heat', talent and huddle lines, Bestiary header", function()
		t.expect(HeatLogic.badge("Small", 10, 10)).toBe("Small: Thawable")
		t.expect(HeatLogic.badge("Medium", 15, 14)).toBe("Medium: Needs 15 Heat")
		t.expect(HeatLogic.badge("Titan", 4500, 0)).toBe("Titan: Needs 4.5K Heat")
		t.expect(HeatLogic.badge("Large", 150, 150)).toBe("Large: Thawable")
		-- the Pets detail line and the Huddles tab effect
		t.expect(BonusText.line({ k = "heat", v = 0.05, st = "on" })).toBe("On show: Heat +5%")
		t.expect(BonusText.line({ k = "heat", v = 0.8, st = "max" })).toBe("On show: Heat +80% (max)")
		t.expect(BonusText.effect("heat", 0.15)).toBe("Heat +15%")
		t.expect(BonusText.bestiary("ember_ram")).toBe("On show: Heat")
		-- the Bestiary header: milestone income and research's Heat, one place for research's Heat
		t.expect(AlbumLogic.headerBonus(0, 0)).toBe("")
		t.expect(AlbumLogic.headerBonus(0.03, 0)).toBe("+3% income")
		t.expect(AlbumLogic.headerBonus(nil, 2)).toBe("Heat +10%")
		t.expect(AlbumLogic.headerBonus(0.03, 4)).toBe("+3% income | Heat +20%")
		t.expect(HeatLogic.researchLine(0)).toBe("")
	end)
end
