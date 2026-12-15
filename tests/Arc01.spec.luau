--!strict
-- ARC-01: gameplay seams. AC1 instant vs deferred release (engine, needs a playtest player),
-- AC3 StatLogic equals the pre-ARC-01 EconomyLogic formulas, AC4 registries, AC5 UnlockLogic.

local QaTarget = require(script.Parent.QaTarget) :: any
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Economy = require(Shared.Config.Economy) :: any
local EconomyData = require(Shared.Config.EconomyData) :: any
local Biomes = require(Shared.Config.Biomes) :: any
local Rarities = require(Shared.Config.Rarities) :: any
local PetsConfig = require(Shared.Config.Pets) :: any
local Modifiers = require(Shared.Config.Modifiers) :: any
local Trace = require(Shared.Config.Trace) :: any
local Abilities = require(Shared.Config.Abilities) :: any
local IceClasses = require(Shared.Config.IceClasses) :: any
local Archetypes = require(Shared.Config.Archetypes) :: any
local EconomyLogic = require(Shared.Logic.EconomyLogic) :: any
local IceLogic = require(Shared.Logic.IceLogic) :: any
local UnlockLogic = require(Shared.Logic.UnlockLogic) :: any

local Server = ServerScriptService:WaitForChild("Server")
local Systems = Server:WaitForChild("Systems")

-- Pre-ARC-01 formulas, copied verbatim from EconomyLogic at commit ecb8300 (thawSpeed: Wide Beam's
-- rev 68 speed x1.4 moved to the line width in rev 69). Rev 69 line width (no pre-ARC-01 formula: the
-- rev 66 tolerance is gone): 1 / Beam Width's speed, Wide Beam x 1 / 1.4, at most 1, at least
-- Trace.WIDTH_FLOOR.
local Legacy = {}
function Legacy.lineWidth(level: number, perks: any): number
	local w = 1 / EconomyLogic.beamSpeed(level)
	if perks and perks.wideBeam then
		w *= 1 / 1.4 -- rev 69: Wide Beam narrows the lines (was rev 68's "Faster thawing x1.4")
	end
	return math.max(math.min(w, 1), Trace.WIDTH_FLOOR)
end
function Legacy.thawSpeed(heat: number, beam: number, perks: any): number
	local s = Economy.BASE_SPEED * EconomyLogic.heatSpeed(heat) * EconomyLogic.beamSpeed(beam)
	if perks then
		if perks.doubleHeat then
			s *= 2
		end
		if perks.heatRush then
			s *= 2
		end
	end
	return math.min(s, Economy.SPEED_CAP)
end
function Legacy.coinMult(perks: any, albumBonus: number?): number
	local m = 1 + (albumBonus or 0)
	if perks then
		if perks.doubleCoins then
			m *= 2
		end
		if perks.festival then
			m *= 2
		end
	end
	return math.min(m, Economy.COIN_MULT_CAP)
end
function Legacy.slotCount(slotsBought: number, perks: any): number
	local n = Economy.BASE_SLOTS + math.clamp(slotsBought, 0, #Economy.SLOT_COSTS)
	if perks then
		if perks.exhibitPlus then
			n += Economy.PASS_SLOTS
		end
		if perks.vip then
			n += Economy.VIP_SLOTS
		end
	end
	return math.min(n, Economy.MAX_SLOTS)
end
-- GAME_SPEC §3 rev 12 (no code before ARC-01): 16 + 0.45 x Boots level; rev 100: 16 + 1 x level, 0..48
function Legacy.walkSpeed(boots: number): number
	return 16 + 1 * boots
end
local LEGACY_THICKNESS = { 1, 1.5, 2.2, 3.2, 4.4, 6, 8, 10 }
local LEGACY_TILT = 1.25

-- every combination of the nine perk flags
local FLAGS =
	{ "wideBeam", "doubleCoins", "exhibitPlus", "doubleHeat", "twinBeam", "vip", "heatRush", "incomeRush", "festival" }
local function perkGrid(): { any }
	local out = {}
	for mask = 0, 2 ^ #FLAGS - 1 do
		local p = {}
		for i, name in FLAGS do
			p[name] = bit32.btest(mask, 2 ^ (i - 1))
		end
		table.insert(out, p)
	end
	return out
end

local ECO = require(Shared.Config.EconomyData) :: any
local ZONE_INCOME: { [string]: number } = {}
for _, z in ECO.zones do
	ZONE_INCOME[z.id] = z.income
end
local RARITY_INCOME: { [string]: number } = {}
for _, r in ECO.rarities do
	RARITY_INCOME[r.id] = r.income
end

return function(t: any)
	-- AC3 -------------------------------------------------------------------------------------
	t.test("ARC-01-AC3 stats equal the pre-ARC-01 formulas on the fixture grid", function()
		local grid = perkGrid()
		local checked, mismatches = 0, 0
		for _, perks in grid do
			for heat = 1, Economy.HEAT_MAX, 3 do
				for beam = 0, Economy.BEAM_MAX, 5 do
					checked += 1
					if EconomyLogic.thawSpeed(heat, beam, perks) ~= Legacy.thawSpeed(heat, beam, perks) then
						mismatches += 1
					end
					if EconomyLogic.lineWidth(beam, perks) ~= Legacy.lineWidth(beam, perks) then
						mismatches += 1
					end
				end
			end
			for _, album in { 0, 0.1, 0.35, 1.2 } do
				checked += 1
				if EconomyLogic.coinMult(perks, album) ~= Legacy.coinMult(perks, album) then
					mismatches += 1
				end
				-- Exhibit income before ARC-01: coinMult, then x2 for Income Rush
				local legacyIncome = Legacy.coinMult(perks, album) * (if perks.incomeRush then 2 else 1)
				if EconomyLogic.incomeMult(perks, album) ~= legacyIncome then
					mismatches += 1
				end
			end
			for slots = 0, #Economy.SLOT_COSTS + 1 do
				checked += 1
				if EconomyLogic.slotCount(slots, perks) ~= Legacy.slotCount(slots, perks) then
					mismatches += 1
				end
			end
			for boots = 0, EconomyData.boots.maxLevel do
				checked += 1
				if math.abs(EconomyLogic.walkSpeed(boots, perks) - Legacy.walkSpeed(boots)) > 1e-9 then
					mismatches += 1
				end
			end
		end
		-- no-perk calls too
		t.expect(EconomyLogic.thawSpeed(1, 0, nil)).toBe(Legacy.thawSpeed(1, 0, nil))
		t.expect(EconomyLogic.coinMult(nil, nil)).toBe(Legacy.coinMult(nil, nil))
		t.expect(mismatches).toBe(0)
		t.expect(checked > 10000).toBe(true)
	end)

	t.test("ARC-01-AC3 thaw times and spawn tilt equal the pre-ARC-01 index tables", function()
		for i, b in Biomes.list do
			t.expect(b.rules.thickness).toBe(LEGACY_THICKNESS[i])
			t.expect(b.rules.tierTilt).toBe(LEGACY_TILT ^ (i - 1))
			-- income moved to rev 3 in ICE-04 (zone base income from EconomyData); before ICE-04 it was b.mult
			t.expect(b.rules.income).toBe(ZONE_INCOME[b.id])
			for _, r in Rarities.list do
				local legacy = r.seam * LEGACY_THICKNESS[i] / 4
				t.expect(EconomyLogic.thawSeconds(r.id, b.id, 4)).toBe(legacy)
			end
		end
	end)

	t.test("ARC-01-AC3 one test-only modifier changes thaw speed without touching Ice", function()
		local before = EconomyLogic.thawSpeed(5, 3, {})
		local entry = { id = "test.arc01", stat = "thawSpeed", source = "test", when = "always", mult = 1.5 }
		table.insert(Modifiers.list, entry)
		local ok, err = pcall(function()
			t.expect(EconomyLogic.thawSpeed(5, 3, {})).toBe(math.min(before * 1.5, Economy.SPEED_CAP))
			-- The offline runner checks the formula and cleanup without loading the live profile store.
			local p = QaTarget.player()
			if p then
				local PlayerData = require(Server.Data.PlayerData) :: any
				assert(PlayerData.get(p), "ARC-01 needs the QA player's loaded profile")
				local Ice = require(Systems:WaitForChild("Ice")) :: any
				-- HTR-01: Ice thaws at the R14 rate; its speed is the R14 factor (rev 69: passes and boosts
				-- only, Beam Width narrows the lines instead). The modifier still reaches Ice without
				-- touching it.
				local perks = (require(Systems.Perks) :: any).get(p)
				local base = Legacy.thawSpeed(1, 0, perks) -- heat level 1, no Beam: boosts only
				t.expect(Ice.speedFor(p)).toBe(math.min(base * 1.5, Economy.SPEED_CAP))
			end
		end)
		table.remove(Modifiers.list, table.find(Modifiers.list, entry))
		t.expect(EconomyLogic.thawSpeed(5, 3, {})).toBe(before)
		if not ok then
			error(err, 0)
		end
	end)

	-- AC4 -------------------------------------------------------------------------------------
	t.test("ARC-01-AC4 every species resolves to a known archetype", function()
		local missing = {}
		for _, sp in PetsConfig.list do
			local a = Archetypes.forSpecies(sp)
			if not a or not Archetypes.byId[a] then
				table.insert(missing, sp.id)
			end
		end
		t.expect(#PetsConfig.list).toBe(#PetsConfig.NUMBERED) -- every species (rev 148: 152; rev 159: 151)
		t.expect(table.concat(missing, ",")).toBe("")
		t.expect(#Archetypes.list).toBe(6)
	end)

	t.test("BST-00 rev 148 chase styles and twists, the same on placeholder and target plans", function()
		-- docs/notes/BESTIARY-148.json `archetype` and `twist` per new species (§2 "Chase")
		local WANT: { [string]: string } = {
			sproutling = "runner",
			honey_queen = "flyer",
			jarling = "jumper",
			glowball_scarab = "heavy",
			tidepool_slime = "jumper",
			glowlure_angler = "trickster",
			sap_slime = "jumper",
			will_o_wisp = "phantom",
			cobble_golem = "heavy",
			mimic_crate = "runner",
			ironclad_golem = "heavy",
			clockwork_centipede = "trickster",
			glowcap_slime = "jumper",
			capling = "runner",
			snapbloom = "heavy",
			crowned_slime = "jumper",
			frost_slime = "jumper",
			drift_pika = "trickster",
			orrery_beetle = "trickster",
			mist_steed = "runner",
			gilded_slime = "jumper",
			giltbun = "jumper",
			shardling = "trickster",
			glintfox = "trickster",
			lantern_watchcat = "jumper",
			prismquill = "runner",
			radiant_sentinel = "heavy",
			gildhorn_stag = "runner",
			shieldhorn = "runner",
			lumenbark_bear = "jumper",
			wandering_bellshrine = "phantom",
		}
		local n = 0
		for id, arch in WANT do
			n += 1
			local sp = PetsConfig.byId[id]
			t.expect(`{id} {Archetypes.forSpecies(sp)}`).toBe(`{id} {arch}`)
			-- the art batches move each to its target plan: the chase must not change with it
			for _, plan in { "object", "golem", "plant", "spirit", sp.plan } do
				t.expect(`{id} on {plan}: {Archetypes.forSpecies({ id = id, plan = plan })}`)
					.toBe(`{id} on {plan}: {arch}`)
			end
		end
		t.expect(n).toBe(31)
		-- the new plans' defaults (§5.3)
		t.expect(
			`{Archetypes.BY_PLAN.object} {Archetypes.BY_PLAN.golem} {Archetypes.BY_PLAN.plant} {Archetypes.BY_PLAN.spirit}`
		).toBe("jumper heavy runner phantom")
		-- twists: the Frost Slime slides; the Mimic Crate's mimic numbers (R27, §5.2; spec rev 159 shelved
		-- the species and blocked BST-07, but its chase style and twist numbers stay for its return)
		t.expect(Archetypes.twistOf("frost_slime")).toBe("slide")
		t.expect(PetsConfig.byId.frost_slime.twist).toBe("slide")
		t.expect(Archetypes.twistOf("mimic_crate")).toBe("mimic")
		t.expect(PetsConfig.byId.mimic_crate.twist).toBe("mimic")
		local m = Archetypes.TWISTS.mimic
		local keys = {
			"every",
			"near",
			"decoys",
			"spreadMin",
			"spreadMax",
			"pose",
			"swaps",
			"swapFor",
			"hide",
			"tellEvery",
			"tellFor",
			"find",
			"findFor",
			"daze",
			"dazeMult",
		}
		local values = {}
		for _, k in keys do
			table.insert(values, `{k}={m[k]}`)
		end
		t.expect(table.concat(values, " ")).toBe(
			"every=7 near=10 decoys=2 spreadMin=3.5 spreadMax=6 pose=0.35 swaps=2 swapFor=0.45 hide=4 tellEvery=1 tellFor=0.2 find=3 findFor=0.25 daze=1.2 dazeMult=0.5"
		)
	end)

	t.test("ARC-01-AC4 every EconomyData class is an IceClass", function()
		t.expect(#IceClasses.list).toBe(#EconomyData.classes)
		for i, c in EconomyData.classes do
			local cls = IceClasses.byId[c.id]
			t.expect(cls ~= nil).toBe(true)
			t.expect(cls.order).toBe(i)
			t.expect(cls.heat).toBe(c.heat)
			t.expect(cls.seconds).toBe(c.seconds)
		end
	end)

	t.test("ARC-01-AC4 every biome carries its rules; starter is the first biome", function()
		for _, b in Biomes.list do
			local r = b.rules
			t.expect(type(r)).toBe("table")
			for _, key in { "thickness", "heat", "gear", "income", "tierTilt" } do
				t.expect(type(r[key])).toBe("number")
			end
			for _, key in { "mechanics", "abilities", "targets", "interactions" } do
				t.expect(type(r[key])).toBe("table")
			end
			local zone
			for _, z in EconomyData.zones do
				if z.id == b.id then
					zone = z
				end
			end
			t.expect(r.heat).toBe(zone.heat)
			t.expect(r.gear).toBe(zone.gear)
		end
		t.expect(Biomes.starter).toBe(Biomes.list[1])
		-- tier tilt reaches spawn weights through rules: equal to the pre-ARC-01 index formula
		for i, b in Biomes.list do
			local w = IceLogic.tierWeights(b.id)
			for ti, r in Rarities.list do
				if (b.mix[ti] or 0) > 0 then
					local legacy = r.spawnWeight * (if r.tier >= 4 then LEGACY_TILT ^ (i - 1) else 1)
					t.expect(w[r.id]).toBe(legacy)
				end
			end
		end
	end)

	t.test("ARC-01-AC4 Twin Beam and Wide Beam are Config/Abilities entries", function()
		local wide = Abilities.byId.wideBeam
		local twin = Abilities.byId.twinBeam
		t.expect(wide ~= nil and twin ~= nil).toBe(true)
		t.expect(wide.grantedBy.key).toBe("wideBeam")
		t.expect(twin.grantedBy.key).toBe("twinBeam")
		t.expect(twin.effect).toBe("seamSpill")
		local ids = {}
		for _, m in Modifiers.list do
			ids[m.id] = true
		end
		for _, id in wide.modifiers do
			t.expect(ids[id] == true).toBe(true)
		end
		-- rev 55 (R38, SKL-01): the owner defined the pet abilities, the follower skills; every pet
		-- entry is kind "pet" with a named effect and its species (tests/PetMeta.spec pins the list)
		for sp, a in Abilities.pet do
			t.expect(a.kind).toBe("pet")
			t.expect(type(a.effect) == "string" and table.find(a.grantedBy.species or {}, sp) ~= nil).toBe(true)
		end
	end)

	-- AC5 -------------------------------------------------------------------------------------
	t.test("ARC-01-AC5 unlock conditions: true exactly when met, else a reason", function()
		local rich = { coins = 500, zones = { birch = true, amber = true }, heater = 4, stats = { freed = 12 } }
		local poor = { coins = 10, zones = { birch = true }, heater = 1, stats = { freed = 0 } }
		local empty = {}
		local cases: { any } = {
			{ c = { kind = "coins", amount = 500 }, yes = rich, no = poor },
			{ c = { kind = "zone", id = "amber" }, yes = rich, no = poor },
			{ c = { kind = "heat", level = 4 }, yes = rich, no = poor },
			{ c = { kind = "stat", stat = "freed", min = 12 }, yes = rich, no = poor },
			{
				c = {
					kind = "all",
					of = {
						{ kind = "coins", amount = 100 } :: any,
						{ kind = "zone", id = "amber" } :: any,
						{ kind = "heat", level = 2 } :: any,
					},
				},
				yes = rich,
				no = poor,
			},
		}
		for _, case in cases do
			local ok, reason = UnlockLogic.check(case.c, case.yes)
			t.expect(ok).toBe(true)
			t.expect(reason).toBe(nil)
			local ok2, reason2 = UnlockLogic.check(case.c, case.no)
			t.expect(ok2).toBe(false)
			t.expect(type(reason2)).toBe("string")
			local ok3 = UnlockLogic.check(case.c, empty)
			t.expect(ok3).toBe(false)
		end
		-- boundary: one Coin short fails, exact amount passes
		t.expect((UnlockLogic.check({ kind = "coins", amount = 11 }, poor))).toBe(false)
		t.expect((UnlockLogic.check({ kind = "coins", amount = 10 }, poor))).toBe(true)
		t.expect((UnlockLogic.check({ kind = "all", of = {} }, poor))).toBe(true)
		local _, why = UnlockLogic.check({ kind = "bogus" } :: any, rich)
		t.expect(why).toBe("unknown condition")
	end)

	-- AC1 (engine) ----------------------------------------------------------------------------
	t.test("ARC-01-AC1 instant grants as before; deferred grants once, later, and refuses twice", function()
		local p = QaTarget.player()
		if not p then
			t.skip("needs a playtest with a player")
		end
		local PlayerData = require(Server.Data.PlayerData) :: any
		local Ice = require(Systems.Ice) :: any
		local Rewards = require(Systems.Rewards) :: any
		local Pets = require(Systems.Pets) :: any
		local Perks = require(Systems.Perks) :: any
		local Achievements = require(Systems.Achievements) :: any
		local AchievementLogic = require(Shared.Logic.AchievementLogic) :: any
		local AchievementsConfig = require(Shared.Config.Achievements) :: any
		local profile = PlayerData.get(p)
		t.expect(profile ~= nil).toBe(true)
		PlayerData.markQA(p)
		-- the whole profile is restored afterwards (pets, Coins, stats, album, ftue, exhibit)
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
		local backup = deepCopy(profile)
		local made: { string } = {}
		local function petCount(): number
			local n = 0
			for _ in profile.pets do
				n += 1
			end
			return n
		end
		-- Achievements (R28, rev 111; the Field Notes before) pay Coins through the Milestone source on the
		-- same catch (a test profile may finish `birch.medium` or `birch.catch5` here, +30 each): the Coins
		-- of the tiers completed since `before` ("id:tier"; only the 36 carried ids pay Coins)
		local function notesSince(before: number): number
			local paidNow = Achievements.paid(p)
			local sum = 0
			for i = before + 1, #paidNow do
				local id = string.match(paidNow[i], "^(.-):%d+$")
				local ach = if id then AchievementsConfig.byId[id] else nil
				if ach and ach.tiers[1].reward.kind == "coins" then
					sum += AchievementLogic.coins(ach)
				end
			end
			return sum
		end

		local ok, err = pcall(function()
			-- instant: same pet and Coins as the pre-ARC-01 Ice.crack. Catch Coins carry the prize's
			-- Spark factor since spec rev 39 (15 s of the pet's income, R26); the blocks below get grade C
			-- (x1.00) so the pre-ARC-01 formula still applies exactly (an unset grade is a random draw).
			local sp = PetsConfig.byId.birch_fawn
			local function gradeC(): any
				local r = IceLogic.fixed(sp.id, os.time())
				r.sk = 4
				return r
			end
			local block = Ice.spawnPersonal(p, gradeC(), "qa")
			t.expect(block ~= nil).toBe(true)
			local n0, c0 = petCount(), profile.coins
			-- ICE-04 (rev 3, R6): 15 s of the pet's income x coin multiplier; ARC-01 itself kept the
			-- pre-ARC-01 value (rarity coins x biome mult), verified at 8abf840 before ICE-04 changed it;
			-- rev 51: the rolled size no longer changes income; rev 122: nor does the variant
			local legacyCoins = math.floor(
				ECO.thawRewardSeconds
					* RARITY_INCOME[sp.rarity]
					* ZONE_INCOME[sp.biome]
					* Legacy.coinMult(Perks.get(p), 0)
			)
			local paid0 = #Achievements.paid(p)
			local cracked, why, prize = Ice.crack(p, block)
			t.expect(cracked).toBe(true)
			t.expect(why).toBe(nil)
			if prize and prize.record then
				table.insert(made, prize.record.id)
			end
			t.expect(petCount()).toBe(n0 + 1)
			t.expect(profile.coins).toBe(math.min(c0 + legacyCoins + notesSince(paid0), Economy.MAX_COINS))
			t.expect(prize.state).toBe("granted")
			t.expect(prize.record.sp).toBe(block.roll.sp)
			t.expect(prize.record.sz).toBe(block.roll.sz)
			t.expect(prize.record.va).toBe(block.roll.va)
			t.expect(prize.record.sk).toBe(4)
			-- a granted prize is never granted again
			t.expect((Rewards.grant(prize))).toBe(false)

			-- deferred (test-only mode): nothing at crack time, one grant later, the second refused
			Rewards.registerMode("deferred", function(pz: any)
				Rewards.setState(pz, "running")
				return true, nil, { granted = false }
			end)
			local block2 = Ice.spawnPersonal(p, gradeC(), "qa")
			local n1, c1 = petCount(), profile.coins
			local cracked2, _, prize2 = Ice.crack(p, block2, nil, "deferred")
			t.expect(cracked2).toBe(true)
			t.expect(petCount()).toBe(n1)
			t.expect(profile.coins).toBe(c1)
			t.expect(prize2.state).toBe("running")
			t.expect(Rewards.get(prize2.id)).toBe(prize2)
			local paid1 = #Achievements.paid(p)
			local g1, _, out1 = Rewards.grant(prize2)
			if out1 and out1.record then
				table.insert(made, out1.record.id)
			end
			t.expect(g1).toBe(true)
			t.expect(petCount()).toBe(n1 + 1)
			t.expect(profile.coins).toBe(math.min(c1 + legacyCoins + notesSince(paid1), Economy.MAX_COINS))
			local g2, why2 = Rewards.grant(prize2)
			t.expect(g2).toBe(false)
			t.expect(why2).toBe("prize granted")
			t.expect(petCount()).toBe(n1 + 1)
			t.expect(prize2.state).toBe("granted")
			t.expect(Rewards.get(prize2.id)).toBe(nil)
			-- a discarded prize can never be granted
			local prize3 = Rewards.create(p, IceLogic.fixed(sp.id, os.time()), "qa")
			t.expect(Rewards.discard(prize3, "test")).toBe(true)
			t.expect((Rewards.grant(prize3))).toBe(false)
			t.expect(Rewards.discard(prize3, "again")).toBe(false)
		end)
		Rewards.unregisterMode("deferred")
		for _, id in made do
			Pets.remove(p, id)
		end
		for k in profile do
			if backup[k] == nil then
				profile[k] = nil
			end
		end
		for k, v in backup do
			profile[k] = deepCopy(v)
		end
		local Sync = require(Systems.Sync) :: any
		Sync.petsFull(p)
		Sync.markDirty(p)
		if not ok then
			error(err, 0)
		end
	end)
end
