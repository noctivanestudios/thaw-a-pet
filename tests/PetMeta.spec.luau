--!strict
-- Pet meta (GAME_SPEC R36 talents, R37 huddles, R38 follower skills, rev 55-60): the pure parts of
-- TAL-01, SKL-01, HDL-01 and HDL-02 (Logic/BonusLogic, Logic/HuddleLogic, Logic/BonusText, the
-- catalogues). Runs offline: lune run tools/sim/run_specs.luau PetMeta.spec

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Abilities = require(Shared.Config.Abilities) :: any
local Biomes = require(Shared.Config.Biomes) :: any
local EconomyData = require(Shared.Config.EconomyData) :: any
local PetsConfig = require(Shared.Config.Pets) :: any
local Rarities = require(Shared.Config.Rarities) :: any
local Talents = require(Shared.Config.Talents) :: any
local UiText = require(Shared.Config.UiText) :: any
local AlbumLogic = require(Shared.Logic.AlbumLogic) :: any
local BonusLogic = require(Shared.Logic.BonusLogic) :: any
local BonusText = require(Shared.Logic.BonusText) :: any
local EconomyLogic = require(Shared.Logic.EconomyLogic) :: any
local ExhibitLogic = require(Shared.Logic.ExhibitLogic) :: any
local HuddleLogic = require(Shared.Logic.HuddleLogic) :: any
local PetInfo = require(Shared.Logic.PetInfo) :: any
local StatLogic = require(Shared.Logic.StatLogic) :: any
local Huddles =
	require(ServerScriptService:WaitForChild("Server"):WaitForChild("PetMeta"):WaitForChild("Huddles")) :: any

local EPIC = Rarities.byId.epic.tier
local LEGENDARY = Rarities.byId.legendary.tier

local function rec(sp: string, stars: number?, extra: { [string]: any }?): any
	local r = { sp = sp, sz = 1, va = "normal", stars = stars or 1, sk = 5, lk = false, bd = false }
	for k, v in (extra or {}) :: { [string]: any } do
		r[k] = v
	end
	return r
end

local function close(a: number, b: number): boolean
	return math.abs(a - b) < 1e-9
end

local function tierOf(sp: string): number
	return Rarities.byId[PetsConfig.byId[sp].rarity].tier
end

local function income(r: any): number
	return EconomyLogic.petIncome(r, PetsConfig.byId[r.sp])
end

-- A profile: pets by uid, exhibit slot -> uid, followers in order.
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

local function compute(p: any, active: number?, offered: { [string]: boolean }?): any
	return BonusLogic.compute(p, { huddles = Huddles.list, active = active or 4, offered = offered })
end

local function find(mods: { any }, id: string): any
	for _, m in mods do
		if m.id == id then
			return m
		end
	end
	return nil
end

-- Huddle catalogue (R37): id, members, kind, place and units.
-- stylua: ignore start
local SPEC_HUDDLES: { any } = {
	{ id = "pondPals", members = { "puddlehop", "lilynewt" }, kind = "heat", place = "follow", units = 3 },
	{ id = "burrowBuddies", members = { "moss_bun", "acorn_squeak" }, kind = "heat", place = "base", units = 3 },
	{ id = "digCrew", members = { "dusty_mole", "tunnel_ferret" }, kind = "coins", place = "follow", units = 3 },
	{ id = "armourClub", members = { "rollshell", "scaleroll" }, kind = "collector", place = "base", units = 3 },
	{ id = "tidePool", members = { "pinch_crab", "tidestar", "shell_hermit" }, kind = "capacity", place = "base", units = 5 },
	{ id = "reefWatch", members = { "coral_seahorse", "inky_octopus", "manta_glider" }, kind = "thaw", place = "follow", units = 5 },
	{ id = "nightShift", members = { "pine_bat", "night_moth", "moon_owl" }, kind = "catch", place = "follow", units = 5 },
	{ id = "maskedBandits", members = { "striped_skunk", "masked_raccoon", "gorge_possum" }, kind = "income", place = "base", units = 5 },
	{ id = "hearthKin", members = { "ember_salamander", "cinder_chick", "coal_piglet", "spark_gecko" }, kind = "heat", place = "base", units = 7 },
	{ id = "skyfire", members = { "cinder_griffin", "obsidian_drake", "solar_phoenix" }, kind = "heat", place = "follow", units = 8 },
	{ id = "glowPool", members = { "glow_newt", "pale_cavefish", "frillgill_axolotl", "axolotl_king" }, kind = "catch", place = "follow", units = 8 },
	{ id = "mushroomRing", members = { "spore_snail", "cap_toad", "puffcap_frog" }, kind = "collector", place = "base", units = 5 },
	{ id = "slideSquad", members = { "snow_penguin", "walrus_pup", "comet_seal" }, kind = "coins", place = "follow", units = 6 },
	{ id = "auroraHerd", members = { "arctic_kit", "aurora_reindeer", "starlight_moth" }, kind = "income", place = "base", units = 7 },
	{ id = "templeKeepers", members = { "shrine_sparrow", "temple_mouse", "jade_carp", "guardian_lion_pup" }, kind = "income", place = "base", units = 7 },
	{ id = "firstDawn", members = { "templeback", "dawnmane_qilin", "lanternwhale" }, kind = "income", place = "follow", units = 8 },
	{ id = "owlParliament", members = { "hootlet", "moon_owl", "seraph_owl" }, kind = "thaw", place = "follow", units = 6 },
	{ id = "shellClub", members = { "pebbleback", "geode_tortoise", "reef_turtle", "kiln_tortoise" }, kind = "cooling", place = "base", units = 7 },
	{ id = "quarryLookouts", members = { "lookout_meerkat", "quarry_shrew" }, kind = "heat", place = "base", units = 3 },
	{ id = "warmCurrents", members = { "stripefin", "bubble_jelly", "coral_seahorse" }, kind = "heat", place = "base", units = 5 },
	{ id = "pineCampfire", members = { "sap_slime", "firefly_beetle", "pine_marten" }, kind = "heat", place = "follow", units = 5 },
	{ id = "lanternPatrol", members = { "moon_maid", "spore_snail" }, kind = "cooling", place = "follow", units = 1 },
	{ id = "airMail", members = { "cloud_courier", "snow_penguin" }, kind = "catch", place = "follow", units = 1 },
	{ id = "dawnChorus", members = { "aurora_princess", "shrine_sparrow" }, kind = "capacity", place = "follow", units = 1 },
	{ id = "temperedBloom", members = { "sir_briar", "cinder_chick" }, kind = "heat", place = "follow", units = 1 },
}
-- stylua: ignore end

return function(t: any)
	-- TAL-01-AC1 ------------------------------------------------------------------------------------
	t.test("TAL-01-AC1 each Epic-or-rarer species has one talent (69) or one skill (19); none below Epic", function()
		local epicPlus, talents, skills = 0, 0, 0
		local perKind: { [string]: number } = {}
		for _, sp in PetsConfig.list do
			local kind = Talents.kindOf(sp.id)
			local skill = Abilities.pet[sp.id]
			if tierOf(sp.id) >= EPIC then
				epicPlus += 1
				t.expect((kind ~= nil) ~= (skill ~= nil)).toBe(true)
			else
				t.expect(kind == nil and skill == nil).toBe(true)
			end
			if kind then
				talents += 1
				perKind[kind] = (perKind[kind] or 0) + 1
				t.expect(table.find(Talents.KINDS, kind) ~= nil).toBe(true)
			end
			if skill then
				skills += 1
			end
		end
		-- rev 145: Glimmeye; rev 148: 12 more (Honey Queen Epic, owner); spec rev 159: the Mimic Crate
		-- (Catch Coins) shelved, so its talent stays in Config/Talents but is not in the catalogue
		t.expect(epicPlus).toBe(88)
		t.expect(talents).toBe(69)
		t.expect(skills).toBe(19)
		-- rev 90: Heat talents (Starback Boar, Anvil Bull, Ember Ram, Cinder Griffin, Lantern Salamander,
		-- Star Mammoth); rev 106 (R44, OVH-03): 12 talents moved to the six tool kinds (Halo Unicorn to
		-- Emergency cooling) and Beluga and Walrus Pup to the Frost aura skill; rev 148: one more of ten
		-- kinds (the table below)
		t.expect(perKind.income).toBe(9)
		t.expect(perKind.thaw).toBe(7)
		t.expect(perKind.catch).toBe(9)
		t.expect(perKind.coins).toBe(5) -- rev 159: the shelved Mimic Crate's is not counted
		t.expect(perKind.collector).toBe(6)
		t.expect(perKind.heat).toBe(9)
		t.expect(perKind.cooling).toBe(7)
		t.expect(perKind.capacity).toBe(8)
		t.expect(perKind.emergency).toBe(4)
		t.expect(perKind.mastery).toBe(5)
		for sp in Talents.BY_SPECIES do
			t.expect(PetsConfig.byId[sp] ~= nil).toBe(true)
		end
		t.expect(Talents.kindOf("mimic_crate")).toBe("coins") -- rev 159: kept for the shelved species' return
		-- §3 Follower skills: seven skills (rev 106: Frost aura), nineteen species (rev 148: Mist Steed,
		-- Radiant Sentinel)
		local bySkill: { [string]: { string } } = {}
		for sp, a in Abilities.pet do
			bySkill[a.id] = bySkill[a.id] or {}
			table.insert(bySkill[a.id], sp)
		end
		t.expect(#bySkill.magnet).toBe(2)
		t.expect(#bySkill.sureFoot).toBe(3)
		t.expect(#bySkill.wideNet).toBe(3)
		t.expect(#bySkill.hearth).toBe(3)
		t.expect(#bySkill.keenNose).toBe(3)
		t.expect(#bySkill.steady).toBe(2)
		t.expect(#bySkill.frostAura).toBe(3)
		t.expect(Talents.kindOf("sunpatch_lynx")).toBe("catch")
		-- BST-00-AC3 (rev 148, docs/notes/BESTIARY-148.json `bonus`): each new Epic-or-rarer species has
		-- exactly this talent kind or follower skill
		local REV148: { [string]: string } = {
			honey_queen = "collector",
			mimic_crate = "coins",
			ironclad_golem = "capacity",
			clockwork_centipede = "mastery",
			snapbloom = "catch",
			crowned_slime = "income",
			mist_steed = "sureFoot",
			radiant_sentinel = "steady",
			gildhorn_stag = "cooling",
			shieldhorn = "emergency",
			lumenbark_bear = "thaw",
			wandering_bellshrine = "heat",
		}
		for id, want in REV148 do
			local skill = Abilities.pet[id]
			local have = Talents.kindOf(id) or (if skill then skill.id else nil)
			t.expect(`{id}:{have}`).toBe(`{id}:{want}`)
		end
	end)

	-- TAL-01-AC2 ------------------------------------------------------------------------------------
	t.test("TAL-01-AC2 talent size, one copy per species, sum and cap, on show only", function()
		-- Elderbark Bear (Legendary, Thaw): +8 % at star 1, +16 % at star 5 (§3 example)
		t.expect(close(BonusLogic.talentValue("thaw", "legendary", 1), 0.08)).toBe(true)
		t.expect(close(BonusLogic.talentValue("thaw", "legendary", 5), 0.16)).toBe(true)
		-- Lanternwhale (Divine, Income): +30 % at star 1, +60 % at star 5
		t.expect(close(BonusLogic.talentValue("income", "divine", 1), 0.30)).toBe(true)
		t.expect(close(BonusLogic.talentValue("income", "divine", 5), 0.60)).toBe(true)
		for _, sp in PetsConfig.list do
			local kind = Talents.kindOf(sp.id)
			if kind then
				for stars = 1, 5 do
					local want = EconomyData.talents.steps[kind]
						* EconomyData.talents.units[sp.rarity]
						* (1 + 0.25 * (stars - 1))
					t.expect(close(BonusLogic.talentOf(rec(sp.id, stars)), want)).toBe(true)
				end
			end
		end
		-- variant, size and Spark change nothing
		local a = BonusLogic.talentOf(rec("elderbark_bear", 2))
		t.expect(BonusLogic.talentOf(rec("elderbark_bear", 2, { va = "golden", sz = 1.4, sk = 9 }))).toBe(a)
		-- one copy per species: most stars, then the higher income
		local p = profile({
			a = rec("elderbark_bear", 1, { va = "golden" }),
			b = rec("elderbark_bear", 2),
			c = rec("polar_cub", 1),
			d = rec("polar_cub", 1, { va = "golden", sk = 7 }), -- rev 122: Spark A, not the look, earns more
		}, { ["1"] = "a", ["2"] = "b", ["3"] = "c", ["4"] = "d" })
		local s = compute(p)
		t.expect(s.talents.elderbark_bear.uid).toBe("b")
		t.expect(income(p.pets.d) > income(p.pets.c)).toBe(true)
		t.expect(s.talents.polar_cub.uid).toBe("d")
		t.expect(close(s.sums.thaw, 0.08 * 1.25 + 0.08)).toBe(true)
		t.expect(s.lines.a.st).toBe("off")
		t.expect(s.lines.b.st).toBe("on")
		-- an inactive slot, a follower and a stored pet add nothing
		local q = profile({
			a = rec("lanternwhale", 5),
			b = rec("templeback", 1),
			c = rec("amberheart_wyrm", 1),
		}, { ["5"] = "a" }, { "b" })
		local qs = compute(q, 4)
		t.expect(next(qs.talents)).toBe(nil)
		t.expect(#BonusLogic.modifiers(qs, 0)).toBe(0)
		-- per kind the sum is capped (Income +100 %)
		local r = profile({
			a = rec("lanternwhale", 5),
			b = rec("dawnmane_qilin", 5),
			c = rec("aurora_leviathan", 5),
			d = rec("star_koi_dragon", 5),
		}, { ["1"] = "a", ["2"] = "c", ["3"] = "d" })
		local rs = compute(r)
		t.expect(rs.sums.income > 1).toBe(true)
		t.expect(rs.totals.income).toBe(EconomyData.talents.caps.income)
		t.expect(rs.lines.a.st).toBe("max")
		t.expect(close(find(BonusLogic.modifiers(rs, 0), "pet.income").mult, 2)).toBe(true)
		-- an offered pet counts for nothing
		local os = compute(r, 4, { a = true, c = true, d = true })
		t.expect(next(os.talents)).toBe(nil)
	end)

	t.test("TAL-01-AC2 no Epic-or-rarer pet on show and no huddle: every stat as before (ARC-01-AC3)", function()
		local p = profile(
			{ a = rec("puddlehop"), b = rec("hootlet", 3), c = rec("moss_bun") },
			{ ["1"] = "a", ["2"] = "b" },
			{ "c" }
		)
		local s = compute(p)
		local mods = BonusLogic.modifiers(s, 0)
		t.expect(#mods).toBe(0)
		local flags = { bonus = mods, doubleCoins = true, incomeRush = true }
		for _, stat in { "thawSpeed", "coinMult", "incomeBoost", "walkSpeed", "slots", "catchCoins", "ringRate" } do
			t.expect(StatLogic.compute(stat, 3, flags))
				.toBe(StatLogic.compute(stat, 3, { doubleCoins = true, incomeRush = true }))
		end
	end)

	t.test(
		"TAL-01 kinds act through their stats: income after the coin cap, catch Coins, ring rate, collector",
		function()
			local p = profile({
				a = rec("amberheart_wyrm", 1), -- income +15 %
				b = rec("pearl_leviathan", 1), -- coins +24 %
				c = rec("sunpatch_lynx", 1), -- catch +5 %
				d = rec("fungus_tortoise", 1), -- collector
			}, { ["1"] = "a", ["2"] = "b", ["3"] = "c", ["4"] = "d" })
			local s = compute(p)
			local flags = { bonus = BonusLogic.modifiers(s, 0), doubleCoins = true, festival = true }
			-- the x6 cap stays on coinMult; Income multiplies after it (EconomyLogic.incomeMult)
			local coin = EconomyLogic.coinMult(flags, 2)
			t.expect(coin).toBe(EconomyData.coinMultCap or coin)
			t.expect(close(EconomyLogic.incomeMult(flags, 2), coin * 1.15)).toBe(true)
			t.expect(close(StatLogic.compute("catchCoins", 1, flags), 1.24)).toBe(true)
			t.expect(close(StatLogic.compute("ringRate", 1, flags), 1.05)).toBe(true)
			local minutes = BonusLogic.talentOf(p.pets.d)
			local seconds = StatLogic.compute("collectorSeconds", ExhibitLogic.CAP_SECONDS, flags)
			t.expect(close(seconds, ExhibitLogic.CAP_SECONDS + minutes * 60)).toBe(true)
			t.expect(close(ExhibitLogic.cap(2, seconds), 2 * seconds)).toBe(true)
			t.expect(ExhibitLogic.cap(2)).toBe(2 * ExhibitLogic.CAP_SECONDS)
			-- the collector total never passes +60 min (at most 120 min)
			t.expect(EconomyData.talents.caps.collector).toBe(60)
		end
	)

	t.test("TAL-01 thaw talents and Hearth narrow the line width (rev 69 lineWidth, WIDTH_ON)", function()
		local p = profile({ a = rec("elderbark_bear", 1) }, { ["1"] = "a" })
		local s = compute(p)
		t.expect(BonusLogic.WIDTH_STAT).toBe("lineWidth")
		t.expect(BonusLogic.WIDTH_ON).toBe(true)
		-- through P0's own path: the player's width with the bonus entries in Perks.get `bonus`
		local mods = BonusLogic.modifiers(s, 0.15)
		local plain = EconomyLogic.lineWidth(0, {})
		local narrowed = EconomyLogic.lineWidth(0, { bonus = mods })
		t.expect(close(narrowed, plain / 1.08 / 1.15)).toBe(true)
		local was = BonusLogic.WIDTH_ON
		BonusLogic.WIDTH_ON = false
		t.expect(find(BonusLogic.modifiers(s, 0.15), "pet.thaw")).toBe(nil)
		t.expect(find(BonusLogic.modifiers(s, 0.15), "pet.hearth")).toBe(nil)
		BonusLogic.WIDTH_ON = true
		local thaw = find(BonusLogic.modifiers(s, 0.15), "pet.thaw")
		local hearth = find(BonusLogic.modifiers(s, 0.15), "pet.hearth")
		BonusLogic.WIDTH_ON = was
		t.expect(thaw.stat).toBe("lineWidth")
		t.expect(close(thaw.mult, 1 / 1.08)).toBe(true)
		t.expect(close(hearth.mult, 1 / 1.15)).toBe(true)
		-- never a thaw speed (R18 heat) entry
		for _, m in BonusLogic.modifiers(s, 0.15) do
			t.expect(m.stat ~= "thawSpeed").toBe(true)
		end
	end)

	-- TAL-01-AC4 ------------------------------------------------------------------------------------
	t.test(
		"TAL-01-AC4 Show best keeps talents, upgrades stars, swaps an Income talent only when income rises",
		function()
			local pets = {
				F1 = rec("moon_owl", 5), -- a high-income follower
				F2 = rec("antler_moose", 1), -- an Income talent follower
				T = rec("elderbark_bear", 1), -- counting Thaw talent on show (low income)
				C = rec("sunpatch_lynx", 1), -- counting Catch talent on show
				C2 = rec("sunpatch_lynx", 2), -- stored, more stars
				-- At x2 per star, the 5-star Coral Rare earns 4,800 against the Wyrm's 3,600.
				W = rec("inky_octopus", 5), -- the weakest earner after the fill
				I = rec("amberheart_wyrm", 1), -- stored Income talent (+15 %), below W's income
				S = rec("moon_owl", 5), -- stored high earner
			}
			t.expect(income(pets.I) < income(pets.W)).toBe(true)
			local exhibit = { ["1"] = "T", ["2"] = "C", ["3"] = "W" }
			local followers = { F1 = true, F2 = true }
			local skip = function(id: string): boolean
				return followers[id] == true
			end
			local out, changed = BonusLogic.showBest(exhibit, pets, 4, skip, nil, 0)
			t.expect(changed).toBe(true)
			t.expect(out["1"]).toBe("T")
			t.expect(out["2"]).toBe("C2")
			local onShow: { [string]: boolean } = {}
			for _, id in out do
				onShow[id] = true
			end
			t.expect(onShow.S and onShow.I).toBe(true)
			t.expect(onShow.W == nil and onShow.C == nil and onShow.F1 == nil and onShow.F2 == nil).toBe(true)
			-- the swap only because steady income rises: a strong weakest earner stays
			local pets2 = {
				T = rec("elderbark_bear", 1),
				C = rec("sunpatch_lynx", 1),
				C2 = rec("sunpatch_lynx", 2),
				W = rec("moon_owl", 2),
				I = rec("amberheart_wyrm", 1),
			}
			local out2 = BonusLogic.showBest({ ["1"] = "T", ["2"] = "C", ["3"] = "W" }, pets2, 3, nil, nil, 0)
			t.expect(out2["3"]).toBe("W")
			t.expect(out2["2"]).toBe("C2")
			local before = BonusLogic.steadyIncome(out2, pets2, 3, 0)
			local trial = table.clone(out2)
			trial["3"] = "I"
			t.expect(BonusLogic.steadyIncome(trial, pets2, 3, 0) < before).toBe(true)
			-- an offered pet keeps its slot (audit A8)
			local out3 = BonusLogic.showBest(exhibit, pets, 4, skip, function(id: string): boolean
				return id == "W"
			end, 0)
			t.expect(out3["3"]).toBe("W")
		end
	)

	-- TAL-01-AC5 / AC6 ------------------------------------------------------------------------------
	t.test("TAL-01-AC5 the bonus line: at most 40 characters, grey when it does not count, (max) at the cap", function()
		for _, sp in PetsConfig.list do
			local kind = Talents.kindOf(sp.id)
			local skill = Abilities.pet[sp.id]
			for stars = 1, 5 do
				for _, st in { "on", "off", "max" } do
					local line: { k: string, v: number, st: string }? = nil
					if kind then
						line = { k = kind, v = BonusLogic.talentValue(kind, sp.rarity, stars), st = st }
					elseif skill then
						-- a skill's line reads "(max)" only at its limit (BonusLogic.compute)
						local v, atMax = BonusLogic.skillLine(skill.id, BonusLogic.units(sp.rarity))
						if st ~= "max" or atMax then
							line = { k = skill.id :: string, v = v :: number, st = st :: string }
						end
					end
					if line then
						local text = BonusText.line(line)
						t.expect((utf8.len(text) or #text) <= BonusText.MAX_LENGTH).toBe(true)
						t.expect(string.find(text, "\u{00B7}", 1, true)).toBe(nil) -- no middle dot
					end
				end
			end
		end
		t.expect(BonusText.line({ k = "thaw", v = 0.08, st = "on" })).toBe("On show: Thaw speed +8%")
		t.expect(BonusText.line({ k = "sureFoot", v = 0.03, st = "on" })).toBe("Following: Sure-foot, walk +3%")
		t.expect(BonusText.line({ k = "income", v = 0.3, st = "max" })).toBe("On show: Income +30% (max)")
		t.expect(BonusText.line({ k = "collector", v = 10, st = "on" })).toBe("On show: Collector +10 min")
		-- the Pets detail row: first (Studio QA 2026-12-05: shown without scrolling), bright when it
		-- counts, grey otherwise; none for Common to Rare
		local p = profile(
			{ a = rec("elderbark_bear", 1), b = rec("elderbark_bear", 1), c = rec("puddlehop") },
			{ ["1"] = "a" }
		)
		local s = compute(p)
		local ctx = { pets = p.pets, exhibit = p.exhibit, slots = 4, followers = {}, incomeMult = 1, bonus = s.lines }
		local on = PetInfo.describe("a", ctx)
		local row = on.rows[1]
		t.expect(row.key).toBe("bonus")
		t.expect(row.value).toBe("On show: Thaw speed +8%")
		t.expect(row.dim).toBe(false)
		local off = PetInfo.describe("b", ctx)
		t.expect(off.rows[1].key).toBe("bonus")
		t.expect(off.rows[1].dim).toBe(true)
		local common = PetInfo.describe("c", ctx)
		for _, r in common.rows do
			t.expect(r.key ~= "bonus").toBe(true)
		end
		-- Bestiary L4: the kind or skill without a number
		t.expect(AlbumLogic.abilities("elderbark_bear")[1]).toBe("On show: Thaw speed")
		t.expect(AlbumLogic.abilities("silverbirch_stag")[1]).toBe("Following: Sure-foot")
		t.expect(#AlbumLogic.abilities("puddlehop")).toBe(0)
	end)

	t.test("TAL-01-AC5 Bestiary L4: the abilities line names every talent kind and skill without a number", function()
		-- The line is built by Logic/BonusText.bestiary, carried as `abilities` by AlbumLogic.entry (a found
		-- species at every level, an unfound one from L4; rev 81) and drawn by BestiaryController as
		-- UiText.bestiary.abilities ("%s") or noAbilities ("Abilities: none", rev 55: Common to Rare).
		local T = UiText.petMeta
		t.expect(UiText.bestiary.abilities).toBe("%s")
		t.expect(UiText.bestiary.noAbilities).toBe("Abilities: none")
		local kinds: { [string]: boolean } = {}
		local skills: { [string]: boolean } = {}
		local album: { [string]: any } = {}
		for n, id in PetsConfig.NUMBERED do
			local sp = PetsConfig.byId[id]
			local line = BonusText.bestiary(id)
			-- the row the Bestiary draws, for the species unfound at L4 and found at L0 (no album entry
			-- until it is found)
			album[id] = nil
			local unfound = AlbumLogic.entry(album, n, 4, nil)
			local unfound3 = AlbumLogic.entry(album, n, 3, nil)
			album[id] = { d = true, v = { normal = true } }
			local found = AlbumLogic.entry(album, n, 0, nil)
			album[id] = nil
			t.expect(`{id} L3 {unfound3.abilities == nil}`).toBe(`{id} L3 true`) -- research L4 reveals it
			local function row(e: any): string
				return if #e.abilities > 0
					then string.format(UiText.bestiary.abilities, table.concat(e.abilities, ", "))
					else UiText.bestiary.noAbilities
			end
			if Rarities.byId[sp.rarity].tier < EPIC then
				t.expect(`{id} {line == nil}`).toBe(`{id} true`)
				t.expect(`{id} {row(unfound)} / {row(found)}`).toBe(`{id} Abilities: none / Abilities: none`)
				continue
			end
			t.expect(`{id} has a line {line ~= nil}`).toBe(`{id} has a line true`)
			local text = line :: string
			local kind = Talents.kindOf(id)
			local ability = Abilities.pet[id]
			if kind then
				kinds[kind] = true
				t.expect(text).toBe(string.format(T.onShow, T.kind[kind]))
			else
				t.expect(ability ~= nil).toBe(true)
				skills[ability.id] = true
				t.expect(text).toBe(string.format(T.following, ability.name))
			end
			-- no number, no sign, no unit; short
			t.expect(`{id} {text:find("[%d%%+]") == nil}`).toBe(`{id} true`)
			t.expect(`{id} {text:find(" min") == nil and text:find("studs") == nil}`).toBe(`{id} true`)
			t.expect(#text <= BonusText.MAX_LENGTH).toBe(true)
			-- the Bestiary row is exactly that line, found or unfound at L4
			t.expect(row(unfound)).toBe(text)
			t.expect(row(found)).toBe(text)
			-- it is the Pets detail line with the number taken off (every star)
			for stars = 1, 5 do
				local detail = BonusText.talentLine(id, stars) :: string
				t.expect(`{id} {stars} {detail:sub(1, #text) == text and #detail > #text}`).toBe(`{id} {stars} true`)
				local rest = detail:sub(#text + 1)
				t.expect(`{id} {stars} {rest:find("%d") ~= nil}`).toBe(`{id} {stars} true`)
			end
		end
		-- every talent kind and every follower skill was covered
		for _, k in Talents.KINDS do
			t.expect(`{k} {kinds[k] == true}`).toBe(`{k} true`)
		end
		local skillCount = 0
		for skill in Abilities.byId do
			if Abilities.byId[skill].kind == "pet" then
				skillCount += 1
				t.expect(`{skill} {skills[skill] == true}`).toBe(`{skill} true`)
			end
		end
		t.expect(skillCount).toBe(7)
	end)

	-- rev 128: the Starter Pack is gone; the Sunpatch Lynx is a normal catchable Amber Epic, and a bound
	-- Lynx saved before rev 128 still counts like any pet
	t.test("TAL-01-AC6 the Lynx's talent line is the Pets detail line; a bound Lynx counts like any pet", function()
		local line = BonusText.talentLine("sunpatch_lynx", 1)
		t.expect(line).toBe("On show: Catch speed +5%")
		local p = profile({ lynx = rec("sunpatch_lynx", 1, { bd = true }) }, { ["1"] = "lynx" })
		local s = compute(p)
		t.expect(BonusText.line(s.lines.lynx)).toBe(line)
		t.expect(close(s.totals.catch, 0.05)).toBe(true)
	end)

	-- SKL-01-AC1 ------------------------------------------------------------------------------------
	t.test("SKL-01-AC1 strength and every skill's value and limit for every species and star", function()
		for sp, a in Abilities.pet do
			local rarity = PetsConfig.byId[sp].rarity
			for stars = 1, 5 do
				local s = EconomyData.talents.units[rarity]
				local state = compute(profile({ a = rec(sp, stars) }, {}, { "a" }))
				t.expect(state.skills[a.id].s).toBe(s)
				t.expect(state.lines.a.v).toBe(BonusLogic.skillLine(a.id, s))
				local v = BonusLogic.skillValues(a.id, s)
				if a.id == "magnet" then
					t.expect(close(v.minutes, math.max(3, 12 / s))).toBe(true)
				elseif a.id == "sureFoot" then
					t.expect(close(v.walk, math.min(0.12, 0.03 * s))).toBe(true)
					t.expect(v.accel).toBe(40)
				elseif a.id == "wideNet" then
					t.expect(close(v.radius, math.min(0.25, 0.05 * s))).toBe(true)
				elseif a.id == "hearth" then
					t.expect(close(v.thaw, math.min(0.15, 0.03 * s))).toBe(true)
				elseif a.id == "keenNose" then
					t.expect(close(v.studs, math.min(200, 80 + 20 * s))).toBe(true)
				elseif a.id == "steady" then
					t.expect(close(v.drain, math.max(0.5, 1 - 0.15 * s))).toBe(true)
					t.expect(close(v.grace, math.min(3, 1 + 0.5 * s))).toBe(true)
				elseif a.id == "frostAura" then
					t.expect(close(v.cooling, math.min(0.2, 0.04 * s))).toBe(true)
				else
					error(`unknown skill {a.id}`)
				end
			end
		end
	end)

	t.test("FAIRY-01 one rarity-scaled skill per fairy and only one unit with a local follower", function()
		for _, pair in { "lanternPatrol", "airMail", "dawnChorus", "temperedBloom" } do
			local def = Huddles.byId[pair]
			local fairy, friend = def.members[1], def.members[2]
			local skill = ({
				lanternPatrol = "keenNose",
				airMail = "wideNet",
				dawnChorus = "hearth",
				temperedBloom = "frostAura",
			})[pair]
			t.expect(PetsConfig.byId[fairy].biome).toBe(PetsConfig.byId[friend].biome)
			for stars = 1, 5 do
				local p = profile({ f = rec(fairy, stars), d = rec(fairy), b = rec(friend) }, {}, { "f", "d" })
				local solo = compute(p)
				t.expect(solo.skills[skill].s).toBe(BonusLogic.units(PetsConfig.byId[fairy].rarity))
				t.expect(#solo.huddles).toBe(0)
				p.followers = { "f", "b" }
				local duo = compute(p)
				t.expect(#duo.huddles).toBe(1)
				t.expect(duo.totals[def.kind]).toBe(BonusLogic.step(def.kind))
				t.expect(#compute(p, 4, { b = true }).huddles).toBe(0)
				p.followers = { "b" }
				p.exhibit = { ["1"] = "f" }
				t.expect(compute(p).skills[skill]).toBe(nil)
				t.expect(#compute(p).huddles).toBe(0)
			end
		end
		local trio = profile(
			{ a = rec("moon_maid"), b = rec("cloud_courier"), c = rec("aurora_princess") },
			{},
			{ "a", "b", "c" }
		)
		t.expect(#compute(trio).huddles).toBe(0)
	end)

	t.test("SKL-01 skills apply only while following; Wide net and Steady feed the catch stats", function()
		local p = profile({ m = rec("manta_glider", 1), k = rec("kiln_tortoise", 1) }, { ["1"] = "m" }, { "k" })
		local s = compute(p)
		t.expect(s.skills.wideNet).toBe(nil) -- on show: no skill
		t.expect(s.skills.steady.uid).toBe("k")
		local flags = { bonus = BonusLogic.modifiers(s, 0) }
		t.expect(close(StatLogic.compute("ringDrain", 0.1, flags), 0.1 * 0.85)).toBe(true)
		t.expect(close(StatLogic.compute("ringGrace", 1, flags), 1.5)).toBe(true)
		p.followers = { "k", "m" }
		p.exhibit = {}
		local s2 = compute(p)
		local flags2 = { bonus = BonusLogic.modifiers(s2, 0) }
		t.expect(close(StatLogic.compute("netRadius", 8, flags2), 8 * 1.05)).toBe(true)
	end)

	t.test("SKL-01-AC4 overlapping Hearth circles use only the strongest validated owner in reach", function()
		local radius = EconomyData.skills.hearth.radius
		local weak = {
			pos = Vector3.zero,
			thaw = BonusLogic.hearthOf(compute(profile({
				f = rec("flare_fennec", 1),
			}, {}, { "f" }))),
		}
		local strong = {
			pos = Vector3.new(30, 0, 0),
			thaw = BonusLogic.hearthOf(compute(profile({
				p = rec("solar_phoenix", 1),
			}, {}, { "p" }))),
		}
		local target = compute(profile({}, {}, {}))
		for _, owners in { { weak, strong }, { strong, weak } } do
			local function at(pos: Vector3?): number
				return BonusLogic.hearthNear(owners, pos, radius)
			end
			t.expect(close(at(weak.pos), 0.03)).toBe(true)
			t.expect(close(at(strong.pos), 0.12)).toBe(true)
			t.expect(close(at(Vector3.new(10, 0, 0)), 0.12)).toBe(true)
			t.expect(close(at(Vector3.new(9.99, 0, 0)), 0.03)).toBe(true)
			local both = BonusLogic.modifiers(target, at(Vector3.new(15, 0, 0)))
			t.expect(close(find(both, "pet.hearth").mult, 1 / 1.12)).toBe(true)
			t.expect(find(both, "pet.hearth").stat).toBe("lineWidth")
			t.expect(at(Vector3.new(50.01, 0, 0))).toBe(0)
			t.expect(at(nil)).toBe(0)
		end
	end)

	-- SKL-01-AC5 ------------------------------------------------------------------------------------
	t.test("SKL-01-AC5 Keen nose: the rarest thawable, unreserved block in range, nearest on a tie", function()
		local me = 7
		local function b(id: string, x: number, tier: number, extra: { [string]: any }?): any
			local block = {
				id = id,
				pos = Vector3.new(x, 0, 0),
				tier = tier,
				heat = 10,
				owner = 0,
				reservedBy = 0,
				zone = "pine",
				cracked = false,
			}
			for k, v in (extra or {}) :: { [string]: any } do
				block[k] = v
			end
			return block
		end
		local blocks = {
			b("common", 10, 1),
			b("rareFar", 90, 3),
			b("rareNear", 50, 3),
			b("reserved", 20, 5, { reservedBy = 99 }),
			b("personal", 20, 6, { owner = 99 }),
			b("hot", 20, 7, { heat = 500 }),
			b("away", 20, 8, { zone = "forge" }),
			b("outside", 150, 9),
			b("cracked", 20, 9, { cracked = true }),
		}
		local origin = Vector3.new(0, 0, 0)
		t.expect(BonusLogic.senseTarget(blocks, origin, "pine", 100, me, 100)).toBe("rareNear")
		-- The owner's overheat excludes only that one block. A second player's pass
		-- reads the same immutable block list and can still mark the nearest rare.
		local waiting = { rareNear = true } :: { [string]: boolean }
		local function sense()
			return BonusLogic.senseTarget(blocks, origin, "pine", 100, me, 100, function(id)
				return waiting[id] == true
			end)
		end
		t.expect(sense()).toBe("rareFar")
		t.expect(BonusLogic.senseTarget(blocks, origin, "pine", 100, 8, 100)).toBe("rareNear")
		waiting.rareFar = true
		t.expect(sense()).toBe("common")
		waiting.common = true
		t.expect(sense()).toBe(nil)
		table.clear(waiting)
		t.expect(sense()).toBe("rareNear")
		-- the owner's own reservation and own personal block are fine
		table.insert(blocks, b("mine", 30, 4, { owner = me, reservedBy = me }))
		t.expect(BonusLogic.senseTarget(blocks, origin, "pine", 100, me, 100)).toBe("mine")
		t.expect(BonusLogic.senseTarget(blocks, origin, nil, 100, me, 100)).toBe(nil)
	end)

	-- SKL-01-AC8 ------------------------------------------------------------------------------------
	t.test("SKL-01-AC8 the same skill never stacks: the strongest applies, the other's line is grey", function()
		local p = profile({
			stag = rec("silverbirch_stag", 3),
			hare = rec("snow_hare", 1),
			manta = rec("manta_glider", 1),
		}, {}, { "stag", "hare", "manta" })
		p.followSlots = 4
		local s = compute(p)
		local mods = BonusLogic.modifiers(s, 0)
		t.expect(close(find(mods, "pet.sureFoot").mult, 1.03)).toBe(true)
		t.expect(find(mods, "pet.wideNet") ~= nil).toBe(true)
		t.expect(s.lines.hare.st).toBe("off")
		t.expect(s.lines.stag.st).toBe("on")
		p.followers = { "hare", "manta" } -- the Stag is stored
		local s2 = compute(p)
		t.expect(close(find(BonusLogic.modifiers(s2, 0), "pet.sureFoot").mult, 1.03)).toBe(true)
		t.expect(s2.lines.hare.st).toBe("on")
		-- a tie: the one that has followed longest
		local tie = profile({ a = rec("snow_hare", 1), b = rec("silverbirch_stag", 1) }, {}, { "b", "a" })
		t.expect(compute(tie).skills.sureFoot.uid).toBe("b")
		-- two Hearth followers: the Phoenix (s 4) at +12 %, never a sum
		local h = profile({ f = rec("flare_fennec", 1), ph = rec("solar_phoenix", 5) }, {}, { "f", "ph" })
		local hs = compute(h)
		t.expect(close(hs.skills.hearth.s, 4)).toBe(true)
		t.expect(close(BonusLogic.hearthOf(hs), 0.12)).toBe(true)
		t.expect(hs.lines.f.st).toBe("off")
		t.expect(hs.lines.ph.st).toBe("on")
	end)

	-- HDL-01-AC1 ------------------------------------------------------------------------------------
	t.test(
		"HDL-01-AC1 25 huddles of 2-4 distinct species, the §3 members, kinds and units, sized to the slots",
		function()
			t.expect(#Huddles.list).toBe(#SPEC_HUDDLES)
			local follow = EconomyData.follow
			local function slotsOpen(zoneIndex: number): number
				local n = follow.free
				for _, z in follow.zones do
					if Biomes.byId[z].index <= zoneIndex then
						n += 1
					end
				end
				return n
			end
			local withLow = 0
			local placesByZone: { [number]: { [string]: number } } = {}
			local placeCount: { [string]: number } = { follow = 0, base = 0 }
			for i, want in SPEC_HUDDLES do
				local def = Huddles.list[i]
				t.expect(def.id).toBe(want.id)
				t.expect(Huddles.byId[def.id]).toBe(def)
				t.expect(def.kind).toBe(want.kind)
				t.expect(def.place).toBe(want.place) -- rev 129
				t.expect(BonusLogic.placeOf(def)).toBe(want.place)
				placeCount[def.place] += 1
				t.expect(#def.members).toBe(#want.members)
				t.expect(#def.members >= 2 and #def.members <= 4).toBe(true)
				local seen: { [string]: boolean } = {}
				local latest, low = 0, false
				for j, sp in def.members do
					t.expect(sp).toBe(want.members[j])
					t.expect(PetsConfig.byId[sp] ~= nil and not seen[sp]).toBe(true)
					seen[sp] = true
					latest = math.max(latest, Biomes.byId[PetsConfig.byId[sp].biome].index)
					if tierOf(sp) < EPIC then
						low = true
					end
				end
				if low then
					withLow += 1
				end
				t.expect(BonusLogic.huddleUnits(def)).toBe(want.units)
				-- rev 129: a follow huddle fits the follow slots open in the zone of its latest member, a
				-- base huddle the free exhibit slots (every player has them)
				if def.place == "follow" then
					t.expect(#def.members <= math.max(2, slotsOpen(latest))).toBe(true)
				else
					t.expect(#def.members <= EconomyData.slots.free).toBe(true)
				end
				local zp = placesByZone[latest] or { follow = 0, base = 0 }
				zp[def.place] += 1
				placesByZone[latest] = zp
			end
			-- Both places in every zone (by the zone of the latest member).
			for _, b in Biomes.list do
				local zp = placesByZone[b.index]
				t.expect(zp ~= nil and zp.follow >= 1 and zp.base >= 1).toBe(true)
			end
			t.expect(placeCount.follow).toBe(14)
			t.expect(placeCount.base).toBe(11)
			t.expect(withLow >= 12).toBe(true)
			t.expect(close(BonusLogic.huddleValue(Huddles.byId.pondPals), 0.15)).toBe(true) -- Heat +15 %
			t.expect(close(BonusLogic.huddleValue(Huddles.byId.shellClub), 0.35)).toBe(true) -- Cooling +35 %
			local legendary = 0
			for _, sp in Huddles.byId.skyfire.members do
				if tierOf(sp) >= LEGENDARY then
					legendary += 1
				end
			end
			t.expect(legendary).toBe(3)
		end
	)

	-- HDL-01-AC3 ------------------------------------------------------------------------------------
	t.test(
		"HDL-01-AC3 active only while every member is in its place; reveal at half; views name found members only",
		function()
			local p = profile({
				a = rec("pinch_crab", 2, { va = "golden" }),
				b = rec("tidestar", 1),
				c = rec("shell_hermit", 4),
				o1 = rec("hootlet", 1),
				o2 = rec("moon_owl", 1),
				o3 = rec("seraph_owl", 1),
				n1 = rec("pine_bat", 1),
				n2 = rec("night_moth", 1),
			}, { ["1"] = "c" }, { "a", "b" })
			-- Tide Pool is a base huddle (rev 129): its members count on active exhibit slots only
			t.expect(#compute(p).huddles).toBe(0) -- two follow, one on show
			p.followers = { "a", "b", "c" }
			p.exhibit = {}
			t.expect(#compute(p).huddles).toBe(0) -- following does not count for a base huddle
			p.followers = {}
			t.expect(#compute(p).huddles).toBe(0) -- a stored member does not count
			p.exhibit = { ["1"] = "a", ["2"] = "b", ["5"] = "c" }
			t.expect(#compute(p).huddles).toBe(0) -- slot 5 is not active with 4 slots
			t.expect(#compute(p, 5).huddles).toBe(1)
			p.exhibit = { ["1"] = "a", ["2"] = "b", ["3"] = "c" }
			local s = compute(p)
			t.expect(#s.huddles).toBe(1)
			t.expect(s.huddles[1].id).toBe("tidePool")
			t.expect(s.huddles[1].place).toBe("base")
			t.expect(close(s.sums.capacity, 0.4)).toBe(true)
			t.expect(#compute(p, 4, { b = true }).huddles).toBe(0) -- an offered member does not count
			p.exhibit = {}
			-- Night Shift is a follow huddle: on show does not count, following does
			p.exhibit = { ["1"] = "n1", ["2"] = "n2", ["3"] = "o2" }
			t.expect(#compute(p).huddles).toBe(0)
			p.exhibit = {}
			-- Moon Owl follows for both Night Shift and Owl Parliament
			p.followers = { "o1", "o2", "o3", "n1", "n2" }
			local both = compute(p)
			t.expect(#both.huddles).toBe(2)
			t.expect(both.huddles[1].place == "follow" and both.huddles[2].place == "follow").toBe(true)
			-- one follow and one base huddle at once: both count
			p.exhibit = { ["1"] = "a", ["2"] = "b", ["3"] = "c" }
			t.expect(#compute(p).huddles).toBe(3)
			p.exhibit = {}
			-- joins its kind's sum and cap: Owl Parliament (thaw +24 %) with a counting thaw talent
			p.exhibit = { ["1"] = "x" }
			p.pets.x = rec("dawnmane_qilin", 5) -- +48 %
			local capped = compute(p)
			t.expect(close(capped.sums.thaw, 0.24 + 0.48)).toBe(true)
			t.expect(capped.totals.thaw).toBe(EconomyData.talents.caps.thaw)
			-- reveal: max(2, ceil(members / 2)) found
			t.expect(HuddleLogic.need(Huddles.byId.pondPals, "half")).toBe(2)
			t.expect(HuddleLogic.need(Huddles.byId.tidePool, "half")).toBe(2)
			t.expect(HuddleLogic.need(Huddles.byId.hearthKin, "half")).toBe(2)
			t.expect(HuddleLogic.need(Huddles.byId.hearthKin, "all")).toBe(4)
			-- a fresh player who found 1 of 3 Tide Pool members: nothing
			local q = profile({ a = rec("pinch_crab") })
			t.expect(#HuddleLogic.step(q, Huddles.list, "half", 100)).toBe(0)
			t.expect(next(q.huddles)).toBe(nil)
			t.expect(#HuddleLogic.views(q, Huddles.list, {})).toBe(0)
			-- 2 of 3: revealed, the two found members named, one empty slot
			q.pets.b = rec("tidestar")
			q.album.tidestar = { d = true, v = {} }
			local ev = HuddleLogic.step(q, Huddles.list, "half", 200)
			t.expect(#ev).toBe(1)
			t.expect(ev[1].id).toBe("tidePool")
			t.expect(ev[1].stage).toBe("half")
			t.expect(q.huddles.tidePool.s).toBe(200)
			local views = HuddleLogic.views(q, Huddles.list, {})
			t.expect(#views).toBe(1)
			local v = views[1]
			t.expect(#v.members).toBe(3)
			t.expect(v.members[1].id == "pinch_crab" and v.members[1].owned).toBe(true)
			t.expect(v.members[2].id == "tidestar" and v.members[2].owned).toBe(true)
			t.expect(next(v.members[3])).toBe(nil) -- no name, id, rarity or zone
			t.expect(v.canPlace).toBe(false)
			t.expect(v.place).toBe("base")
			t.expect(v.placed).toBe(0)
			t.expect(v.complete).toBe(false)
			-- placed counts the member species in its own place only
			q.exhibit = { ["1"] = "a" }
			q.followers = { "b" }
			local pv = HuddleLogic.views(q, Huddles.list, BonusLogic.placeSets(q, nil, 4))[1]
			t.expect(pv.placed).toBe(1)
			t.expect(pv.active).toBe(false)
			q.exhibit = {}
			q.followers = {}
			-- "all": nothing before every member is found
			local r = profile({ a = rec("pinch_crab"), b = rec("tidestar") })
			t.expect(#HuddleLogic.step(r, Huddles.list, "all", 1)).toBe(0)
			t.expect(next(r.huddles)).toBe(nil)
			-- a view never carries a count of hidden huddles or a progress value
			for key in v do
				t.expect(table.find({
					"id",
					"name",
					"kind",
					"value",
					"members",
					"place",
					"active",
					"complete",
					"placed",
					"canPlace",
				}, key) ~= nil).toBe(true)
			end
		end
	)

	t.test(
		"HDL-01 completion, release keeps the member named, a 2-member huddle reveals and completes at once",
		function()
			local q = profile({ a = rec("pinch_crab"), b = rec("tidestar"), c = rec("shell_hermit") })
			local ev = HuddleLogic.step(q, Huddles.list, "half", 10)
			t.expect(#ev).toBe(2)
			t.expect(ev[2].stage).toBe("complete")
			t.expect(q.huddles.tidePool.f).toBe(10)
			q.pets.c = nil -- released; the Bestiary keeps it found
			t.expect(#HuddleLogic.step(q, Huddles.list, "half", 20)).toBe(0)
			local v = HuddleLogic.views(q, Huddles.list, {})[1]
			t.expect(v.members[3].id).toBe("shell_hermit")
			t.expect(v.members[3].owned).toBe(false)
			local pond = profile({ a = rec("puddlehop"), b = rec("lilynewt") })
			local pev = HuddleLogic.step(pond, Huddles.list, "half", 5)
			t.expect(#pev).toBe(2)
			t.expect(pond.huddles.pondPals.s == 5 and pond.huddles.pondPals.f == 5).toBe(true)
		end
	)

	-- HDL-01-AC4 (pure part) -------------------------------------------------------------------------
	t.test("HDL-01-AC4 Follow them plans: stored first, free slots first, protected huddles, refusals", function()
		-- Night Shift (follow, rev 129): Pine Bat, Night Moth, Moon Owl
		local function base(): any
			local p = profile({
				pb = rec("pine_bat", 1),
				pb2 = rec("pine_bat", 3),
				nm = rec("night_moth", 1),
				mo = rec("moon_owl", 1),
				ph = rec("puddlehop"),
				ln = rec("lilynewt"),
				stag = rec("silverbirch_stag"),
				hoot = rec("hootlet"),
				pc = rec("pinch_crab"),
				ts = rec("tidestar"),
				sh = rec("shell_hermit"),
			})
			p.huddles = { nightShift = { s = 1, f = 1 }, pondPals = { s = 1, f = 1 }, tidePool = { s = 1, f = 1 } }
			return p
		end
		local ctx = { list = Huddles.list }
		-- free slots, all stored: most stars first
		local p = base()
		p.followSlots = 3
		local plan = HuddleLogic.followPlan(p, "nightShift", ctx)
		t.expect(#plan.add).toBe(3)
		t.expect(plan.add[1]).toBe("pb2")
		t.expect(#plan.remove).toBe(0)
		t.expect(HuddleLogic.apply(p, plan)).toBe(true)
		t.expect(#p.followers).toBe(3)
		-- replacements: Pond Pals is active (protected); the plain follower goes before the skill one
		local q = base()
		q.followSlots = 5
		q.followers = { "ph", "ln", "stag", "hoot" }
		local qp = HuddleLogic.followPlan(q, "nightShift", { list = Huddles.list, skilled = { stag = true } })
		t.expect(#qp.remove).toBe(2)
		t.expect(qp.remove[1]).toBe("hoot")
		t.expect(qp.remove[2]).toBe("stag")
		HuddleLogic.apply(q, qp)
		t.expect(#q.followers).toBe(5)
		t.expect(table.find(q.followers, "ph") ~= nil and table.find(q.followers, "ln") ~= nil).toBe(true)
		-- too few free and replaceable slots
		local r = base()
		r.followSlots = 4
		r.followers = { "ph", "ln", "stag", "hoot" }
		local none, why = HuddleLogic.followPlan(r, "nightShift", ctx)
		t.expect(none).toBe(nil)
		t.expect(why).toBe("slots")
		t.expect(#r.followers).toBe(4)
		-- the only copy on show: taken from its slot, which stays empty
		local s = base()
		s.pets.pb2 = nil
		s.exhibit = { ["2"] = "pb" }
		local sp = HuddleLogic.followPlan(s, "nightShift", ctx)
		t.expect(table.find(sp.add, "pb") ~= nil).toBe(true)
		HuddleLogic.apply(s, sp)
		t.expect(s.exhibit["2"]).toBe(nil)
		-- the only copy offered in a trade
		local tr = base()
		tr.pets.pb2 = nil
		local _, tw = HuddleLogic.followPlan(tr, "nightShift", { list = Huddles.list, offered = { pb = true } })
		t.expect(tw).toBe("trade")
		-- a found member not owned now
		local m = base()
		m.pets.mo = nil
		local _, mw = HuddleLogic.followPlan(m, "nightShift", ctx)
		t.expect(mw).toBe("members")
		-- unrevealed and unknown ids get the same answer
		local h = base()
		local _, hw = HuddleLogic.followPlan(h, "glowPool", ctx)
		local _, uw = HuddleLogic.followPlan(h, "notAHuddle", ctx)
		t.expect(hw).toBe("hidden")
		t.expect(uw).toBe("hidden")
		-- rev 129: Follow them refuses a base huddle (its own button is Put on base)
		local _, bw = HuddleLogic.followPlan(h, "tidePool", ctx)
		t.expect(bw).toBe("place")
	end)

	-- HDL-01-AC6 (pure part, spec rev 129) ----------------------------------------------------------
	t.test("HDL-01-AC6 Put on base plans: on show stays, stored first, free slots, then the weakest earners", function()
		-- Tide Pool (base): Pinch Crab, Tidestar, Shell Hermit
		local function base(): any
			local p = profile({
				pc = rec("pinch_crab", 1),
				pc2 = rec("pinch_crab", 3),
				ts = rec("tidestar", 1),
				sh = rec("shell_hermit", 1),
				T = rec("elderbark_bear", 1), -- a counting Thaw talent when on show
				mb = rec("moss_bun"), -- Burrow Buddies (base)
				as = rec("acorn_squeak"),
				w1 = rec("puddlehop"),
				w2 = rec("lilynewt"),
				X = rec("moon_owl", 5), -- a high earner
				pb = rec("pine_bat"),
			})
			p.huddles = { tidePool = { s = 1, f = 1 }, burrowBuddies = { s = 1, f = 1 }, nightShift = { s = 1 } }
			return p
		end
		local ctx = { list = Huddles.list, active = 4 }
		-- free slots, all stored: most stars first, lowest slot first
		local p = base()
		local plan = HuddleLogic.basePlan(p, "tidePool", ctx)
		t.expect(#plan.add).toBe(3)
		t.expect(plan.add[1]).toBe("pc2")
		t.expect(plan.slots[1] == 1 and plan.slots[2] == 2 and plan.slots[3] == 3).toBe(true)
		t.expect(#plan.remove).toBe(0)
		local changed, fol = HuddleLogic.applyBase(p, plan)
		t.expect(changed).toBe(true)
		t.expect(fol).toBe(false)
		t.expect(#compute(p).huddles).toBe(1)
		-- a member already on show stays; only the others move
		local q = base()
		q.exhibit = { ["2"] = "ts" }
		local qp = HuddleLogic.basePlan(q, "tidePool", ctx)
		t.expect(#qp.add).toBe(2)
		t.expect(table.find(qp.add, "ts")).toBe(nil)
		t.expect(qp.slots[1] == 1 and qp.slots[2] == 3).toBe(true)
		-- a copy on an inactive slot counts as stored and moves to an active one
		local z = base()
		z.pets.pc = nil
		z.exhibit = { ["6"] = "pc2" }
		local zp = HuddleLogic.basePlan(z, "tidePool", ctx)
		t.expect(zp.add[1]).toBe("pc2")
		HuddleLogic.applyBase(z, zp)
		t.expect(z.exhibit["6"]).toBe(nil)
		t.expect(z.exhibit["1"]).toBe("pc2")
		-- the only copy follows: it leaves the followers for the base
		local f = base()
		f.followers = { "sh" }
		local fp = HuddleLogic.basePlan(f, "tidePool", ctx)
		t.expect(table.find(fp.add, "sh") ~= nil).toBe(true)
		local _, fol2 = HuddleLogic.applyBase(f, fp)
		t.expect(fol2).toBe(true)
		t.expect(#f.followers).toBe(0)
		-- a full base: the weakest earners go to storage; a counting talent stays
		local w = base()
		w.exhibit = { ["1"] = "T", ["2"] = "w1", ["3"] = "X", ["4"] = "w2" }
		local wp = HuddleLogic.basePlan(w, "tidePool", ctx)
		t.expect(#wp.remove).toBe(3)
		t.expect(table.find(wp.remove, "T")).toBe(nil)
		t.expect(wp.remove[3]).toBe("X") -- the highest earner goes last
		HuddleLogic.applyBase(w, wp)
		t.expect(w.exhibit["1"]).toBe("T")
		t.expect(#compute(w).huddles).toBe(1)
		t.expect(ExhibitLogic.slotOf(w.exhibit, "w1")).toBe(nil)
		-- not enough room: the talent and an active base huddle's members are never replaced
		local r = base()
		r.exhibit = { ["1"] = "T", ["2"] = "mb", ["3"] = "as", ["4"] = "w1" }
		local none, why = HuddleLogic.basePlan(r, "tidePool", ctx)
		t.expect(none).toBe(nil)
		t.expect(why).toBe("slots")
		t.expect(r.exhibit["2"]).toBe("mb")
		-- an offered pet keeps its slot and is never added
		local o = base()
		o.exhibit = { ["1"] = "T", ["2"] = "w1", ["3"] = "X", ["4"] = "w2" }
		local _, ow = HuddleLogic.basePlan(o, "tidePool", { list = Huddles.list, active = 4, offered = { w2 = true } })
		t.expect(ow).toBe("slots")
		local tr = base()
		tr.pets.pc2 = nil
		local _, tw = HuddleLogic.basePlan(tr, "tidePool", { list = Huddles.list, active = 4, offered = { pc = true } })
		t.expect(tw).toBe("trade")
		-- refusals shared with Follow them
		local h = base()
		h.pets.sh = nil
		local _, mw = HuddleLogic.basePlan(h, "tidePool", ctx)
		t.expect(mw).toBe("members")
		local _, hw = HuddleLogic.basePlan(h, "glowPool", ctx)
		local _, uw = HuddleLogic.basePlan(h, "notAHuddle", ctx)
		t.expect(hw == "hidden" and uw == "hidden").toBe(true)
		local _, pw = HuddleLogic.basePlan(base(), "nightShift", ctx)
		t.expect(pw).toBe("place")
		-- Show best keeps an active base huddle's members on show (BonusLogic.baseKeep)
		local k = base()
		k.exhibit = { ["1"] = "pc", ["2"] = "ts", ["3"] = "sh" }
		local keep = BonusLogic.baseKeep(k, Huddles.list, 4)
		t.expect(keep.pc and keep.ts and keep.sh).toBe(true)
		local out = BonusLogic.showBest(k.exhibit, k.pets, 4, nil, nil, 0, keep)
		local onShow: { [string]: boolean } = {}
		for _, id in out do
			onShow[id] = true
		end
		t.expect(onShow.pc and onShow.ts and onShow.sh).toBe(true)
		-- without the keep, Show best trades a member for a higher earner
		local out2 = BonusLogic.showBest(k.exhibit, k.pets, 4, nil, nil, 0)
		local plain: { [string]: boolean } = {}
		for _, id in out2 do
			plain[id] = true
		end
		t.expect(plain.pc and plain.ts and plain.sh).toBe(nil)
	end)

	-- rev 129: the huddle achievement (gen.huddle, stat "huddles") counts complete synergies of both places
	t.test("HDL-01 rev 129: the synergy achievement counts complete follow and base synergies alike", function()
		local Achievements = require(Shared.Config.Achievements) :: any
		local AchievementLogic = require(Shared.Logic.AchievementLogic) :: any
		local ach = Achievements.byId["gen.huddle"]
		t.expect(ach ~= nil).toBe(true)
		local p = profile({})
		p.huddles = { tidePool = { s = 1, f = 2 } } -- base
		local rule = ach.tiers[1].rule
		t.expect(rule.value).toBe("huddles")
		t.expect(AchievementLogic.quantity(p, rule)).toBe(1)
		p.huddles.nightShift = { s = 1, f = 3 } -- follow
		p.huddles.digCrew = { s = 1 } -- revealed only: not complete
		t.expect(AchievementLogic.quantity(p, rule)).toBe(2)
	end)

	-- HDL-01-AC5 (pure part) -------------------------------------------------------------------------
	t.test("HDL-01-AC5 load repair drops unknown keys and values without s; the backfill reveals quietly", function()
		local data: any = {
			huddles = {
				pondPals = { s = 5 },
				fake = { s = 1 },
				tidePool = { f = 3 },
				digCrew = "yes",
				reefWatch = { s = 2, f = "x" },
			},
		}
		local repaired = HuddleLogic.sanitize(data, Huddles.byId)
		t.expect(#repaired).toBe(4)
		t.expect(data.huddles.pondPals.s).toBe(5)
		t.expect(data.huddles.fake == nil and data.huddles.tidePool == nil and data.huddles.digCrew == nil).toBe(true)
		t.expect(data.huddles.reefWatch.s == 2 and data.huddles.reefWatch.f == nil).toBe(true)
		local scalar: any = { huddles = 4 }
		HuddleLogic.sanitize(scalar, Huddles.byId)
		t.expect(type(scalar.huddles)).toBe("table")
		-- an existing collection: 3 fully found (one member released since), 2 of 3 of another
		local p = profile({
			a = rec("puddlehop"),
			b = rec("lilynewt"),
			c = rec("moss_bun"),
			d = rec("acorn_squeak"),
			e = rec("dusty_mole"),
			f = rec("tunnel_ferret"),
			g = rec("pine_bat"),
			h = rec("night_moth"),
		})
		p.pets.f = nil -- released: still found
		HuddleLogic.step(p, Huddles.list, "half", 77) -- Systems/Bonuses runs this quietly at load
		for _, id in { "pondPals", "burrowBuddies", "digCrew" } do
			t.expect(p.huddles[id].s == 77 and p.huddles[id].f == 77).toBe(true)
		end
		t.expect(p.huddles.nightShift.s).toBe(77)
		t.expect(p.huddles.nightShift.f).toBe(nil)
		local views = HuddleLogic.views(p, Huddles.list, {})
		t.expect(#views).toBe(4)
		for _, v in views do
			if v.id == "digCrew" then
				t.expect(v.members[2].id == "tunnel_ferret" and v.members[2].owned == false).toBe(true)
			end
		end
	end)
end
