--!strict
-- OVH-03 tool stats (GAME_SPEC R44, R36, R37, R38; §3 Overheat and tool power, §4 Upgrades; spec rev
-- 106): the Upgrades rows Cooling, Overheat Limit, the tool-kind talents and huddles and
-- the Frost aura follower skill, combined by Logic/ToolStatsLogic.fromSources (Systems/Bonuses.toolStats,
-- the Systems/Overheat stats source). Pure tests run offline (`lune run tools/sim/run_specs.luau
-- Ovh03.spec`); the engine ones need Play and skip offline.
--
-- OVH-03-AC1: row steps, talent sizes, pets' caps, then the row, then the totals (and the corridor cap);
--   an offered pet gives nothing; the stats are read once, at the attempt's start.
-- OVH-03-AC2 (unit): BuyUpgrade's rules for the rows (next level only, max 7, zone n + 1, the
--   EconomyData.tool price, sink Tool, sku <row><n>); Reconcile fills 0 and Migrate.sanitize clamps.
--   (engine): the live purchase spends through Wallet with the Tool sink and saves the level.
-- OVH-03-AC3: Config/Talents, PetMeta/Huddles and Config/Abilities after rev 106.
-- OVH-03-AC4 (unit): Frost aura's reach, only the strongest; (engine): 3 players in Studio.
-- OVH-03-AC5 (text part): the row lines, hidden before Amber, "Opens in Coral Tide" without a price,
--   the Pets detail lines within 40 characters. (Visual part: docs/notes/OVH-03.md.)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local EconomyData = require(Shared.Config.EconomyData) :: any
local Biomes = require(Shared.Config.Biomes) :: any
local Talents = require(Shared.Config.Talents) :: any
local Abilities = require(Shared.Config.Abilities) :: any
local PetsConfig = require(Shared.Config.Pets) :: any
local UiText = require(Shared.Config.UiText) :: any
local OverheatLogic = require(Shared.Logic.OverheatLogic) :: any
local ToolStatsLogic = require(Shared.Logic.ToolStatsLogic) :: any
local PowerLogic = require(Shared.Logic.PowerLogic) :: any
local UpgradeLogic = require(Shared.Logic.UpgradeLogic) :: any
local BonusLogic = require(Shared.Logic.BonusLogic) :: any
local BonusText = require(Shared.Logic.BonusText) :: any
local SkillFxLogic = require(Shared.Logic.SkillFxLogic) :: any
local QaTarget = require(script.Parent.QaTarget) :: any

local DataFolder = ServerScriptService:WaitForChild("Server"):WaitForChild("Data")
local Migrate = require(DataFolder:WaitForChild("Migrate")) :: any
local Template = require(DataFolder:WaitForChild("Template")) :: any
local Huddles =
	require(ServerScriptService:WaitForChild("Server"):WaitForChild("PetMeta"):WaitForChild("Huddles")) :: any

local ROWS = { "cooling", "capacity" }

local function close(a: number, b: number): boolean
	return math.abs(a - b) < 1e-9
end

local function rec(sp: string, stars: number?): any
	return { sp = sp, sz = 1, va = "normal", stars = stars or 1, sk = 5, lk = false, bd = false }
end

-- A pet-meta profile: pets by uid, exhibit slot -> uid, followers in order.
local function petProfile(pets: { [string]: any }, exhibit: { [string]: string }?, followers: { string }?): any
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

-- An Upgrades profile (the fields UpgradeLogic reads), zones up to and including `upTo`.
local function zonesUpTo(id: string): { [string]: boolean }
	local out = {}
	for _, b in Biomes.list do
		out[b.id] = true
		if b.id == id then
			break
		end
	end
	return out
end

local function profile(fields: { [string]: any }): { [string]: any }
	local p: { [string]: any } = {
		coins = 0,
		heater = 1,
		beam = 0,
		boots = 0,
		net = 0,
		slotsBought = 0,
		bestiaryLevel = 0,
		followSlots = 1,
		followers = {},
		cooling = 0,
		capacity = 0,
		zones = { [Biomes.starter.id] = true },
	}
	for k, v in fields do
		p[k] = v
	end
	return p
end

local function snapshot(p: { [string]: any }): string
	return `{p.coins}|{p.cooling}|{p.capacity}`
end

local function source(file: string, instancePath: { string }): string?
	local okStudio, fromStudio = pcall(function()
		local node: Instance = game
		for _, name in instancePath do
			local child = node:FindFirstChild(name)
			if not child then
				return nil
			end
			node = child
		end
		return (node :: any).Source
	end)
	if okStudio and type(fromStudio) == "string" then
		return fromStudio
	end
	local okFile, fromFile = pcall(function()
		local fs = (require :: any)("@lune/fs")
		return fs.readFile(file)
	end)
	return if okFile and type(fromFile) == "string" then fromFile else nil
end

local function count(text: string, needle: string): number
	local n, from = 0, 1
	while true do
		local at = string.find(text, needle, from, true)
		if not at then
			return n
		end
		n += 1
		from = at + #needle
	end
end

return function(t: any)
	-- OVH-03-AC1 -------------------------------------------------------------------------------------
	t.test("OVH-03-AC1 rows: Cooling +6 %, Overheat Limit +12 % a level, 0..7", function()
		t.expect(ToolStatsLogic.ROW_MAX).toBe(7)
		t.expect(table.concat(ToolStatsLogic.ROWS, ",")).toBe("cooling,capacity")
		for n = 0, 7 do
			t.expect(close(ToolStatsLogic.rowShare("cooling", n), 0.06 * n)).toBe(true)
			t.expect(close(ToolStatsLogic.rowShare("capacity", n), 0.12 * n)).toBe(true)
		end
		-- a saved level outside 0..7 or not whole reads clamped and whole; anything else 0
		t.expect(ToolStatsLogic.rowLevel(9)).toBe(7)
		t.expect(ToolStatsLogic.rowLevel(-2)).toBe(0)
		t.expect(ToolStatsLogic.rowLevel(2.7)).toBe(2)
		t.expect(ToolStatsLogic.rowLevel(0 / 0)).toBe(0)
		t.expect(ToolStatsLogic.rowLevel("3")).toBe(0)
		t.expect(ToolStatsLogic.rowShare("nope", 3)).toBe(0)
		-- the row alone through fromSources (stat names: capacity is the `limit` stat)
		local st = ToolStatsLogic.fromSources({ levels = { cooling = 3, capacity = 2 } })
		t.expect(close(st.cooling, 0.18) and close(st.limit, 0.24)).toBe(true)
		t.expect(st.emergency + st.mastery).toBe(0)
	end)

	t.test("OVH-03-AC1 talents: step x rarity units x (1 + 0.25 x (stars - 1)) with the §3 tool steps", function()
		local steps = { cooling = 0.05, capacity = 0.08, emergency = 0.1, mastery = 0.08 }
		local caps = { cooling = 0.4, capacity = 0.6, emergency = 0.6, mastery = 0.5 }
		for kind, step in steps do
			t.expect(`{kind} {EconomyData.talents.steps[kind]}`).toBe(`{kind} {step}`)
			t.expect(`{kind} {EconomyData.talents.caps[kind]}`).toBe(`{kind} {caps[kind]}`)
			for _, rarity in { "epic", "legendary", "mythic", "celestial", "transcendent", "divine" } do
				for stars = 1, 5 do
					local want = step * EconomyData.talents.units[rarity] * (1 + 0.25 * (stars - 1))
					t.expect(close(BonusLogic.talentValue(kind, rarity, stars), want)).toBe(true)
				end
			end
		end
		-- overheat.petCaps (OverheatLogic.stats caps the pets' sums with it) holds the same numbers as the
		-- talent caps of each stat's kind (BonusLogic caps the per-kind totals with those)
		for stat, kind in ToolStatsLogic.KIND do
			t.expect(`{stat} {EconomyData.overheat.petCaps[stat]}`).toBe(`{stat} {EconomyData.talents.caps[kind]}`)
		end
		-- §3 examples: Mosscoat Badger (Epic) Cooling +5 %, +10 % at star 5; Drillhorn Rhino (Legendary)
		-- Cooling +10 %; a Celestial Emergency cooling at star 1: 40 %
		t.expect(close(BonusLogic.talentOf(rec("mosscoat_badger", 1)), 0.05)).toBe(true)
		t.expect(close(BonusLogic.talentOf(rec("mosscoat_badger", 5)), 0.1)).toBe(true)
		t.expect(close(BonusLogic.talentOf(rec("drillhorn", 1)), 0.1)).toBe(true)
		t.expect(close(BonusLogic.talentOf(rec("comet_seal", 1)), 0.4)).toBe(true)
		-- huddles: Pond Pals Heat +15 %, Tide Pool Overheat limit +40 %, Shell Club Cooling +35 %
		t.expect(close(BonusLogic.huddleValue(Huddles.byId.pondPals), 0.15)).toBe(true)
		t.expect(close(BonusLogic.huddleValue(Huddles.byId.tidePool), 0.4)).toBe(true)
		t.expect(close(BonusLogic.huddleValue(Huddles.byId.shellClub), 0.35)).toBe(true)
	end)

	t.test("OVH-03-AC1 pets' sum capped, then the row, then the total cap; the corridor at most x1.8", function()
		-- the pets' caps (40 / 60 / 20 / 40 / 60 / 50 %) apply before the row
		local over = ToolStatsLogic.fromSources({
			totals = { cooling = 0.9, capacity = 0.9, emergency = 0.9, mastery = 0.9 },
		})
		t.expect(close(over.cooling, 0.4) and close(over.limit, 0.6)).toBe(true)
		t.expect(close(over.emergency, 0.6) and close(over.mastery, 0.5)).toBe(true)
		-- pets at cap + the row at 7 (+ the aura on Cooling): the totals cap 60 / 100 / 40 %
		local full = ToolStatsLogic.fromSources({
			totals = { cooling = 0.4, capacity = 0.6 },
			levels = { cooling = 7, capacity = 7 },
			aura = 0.2,
		})
		t.expect(close(full.cooling, 0.6) and close(full.limit, 1.0)).toBe(true)
		-- below the caps every part adds
		local mid = ToolStatsLogic.fromSources({
			totals = { cooling = 0.05, capacity = 0.16 },
			levels = { cooling = 2, capacity = 1 },
			aura = 0.08,
		})
		t.expect(close(mid.cooling, 0.05 + 0.08 + 0.12)).toBe(true)
		t.expect(close(mid.limit, 0.16 + 0.12)).toBe(true)
		-- the aura on its own stops at overheat.auraCap (20 %)
		t.expect(close(ToolStatsLogic.fromSources({ aura = 0.5 }).cooling, 0.2)).toBe(true)
		-- garbage sources read as 0
		local junk = ToolStatsLogic.fromSources({ totals = { cooling = 0 / 0 }, levels = { cooling = "7" }, aura = -1 })
		t.expect(junk.cooling).toBe(0)
		-- the tool: capacity x (1 + Overheat Limit), cost x (1 - Cooling), corridor at most CORRIDOR_MAX
		t.expect(PowerLogic.CORRIDOR_MAX).toBe(1.8)
		local tool = OverheatLogic.tool({ zone = "amber", ratio = 1, stats = full })
		t.expect(close(tool.cap, OverheatLogic.zoneCapacity("amber") * 2)).toBe(true)
		local normal = OverheatLogic.mode(tool, "normal")
		t.expect(normal.corridor <= PowerLogic.CORRIDOR_MAX + 1e-9).toBe(true)
		t.expect(close(normal.overheat, OverheatLogic.mode(nil, "normal").overheat * 0.4)).toBe(true)
	end)

	t.test("OVH-03-AC1 through BonusLogic: on show, following, Frost aura; an offered pet gives nothing", function()
		local p = petProfile({
			badger = rec("mosscoat_badger", 1), -- on show: Cooling +5 %
			rhino = rec("drillhorn", 1), -- on show: Cooling +10 %
			hop = rec("puddlehop", 1), -- Pond Pals, following: Heat +15 %
			newt = rec("lilynewt", 1),
			pup = rec("walrus_pup", 1), -- following: Frost aura s 1, +4 %
		}, { ["1"] = "badger", ["2"] = "rhino" }, { "hop", "newt", "pup" })
		local s = compute(p)
		t.expect(close(s.totals.cooling, 0.15)).toBe(true)
		t.expect(close(s.totals.heat, 0.15)).toBe(true)
		t.expect(close(BonusLogic.frostOf(s), 0.04)).toBe(true)
		-- tool kinds and Frost aura give no Perks modifier (they reach the attempt's tool only)
		t.expect(#BonusLogic.modifiers(s, 0)).toBe(0)
		local st =
			ToolStatsLogic.fromSources({ totals = s.totals, levels = { cooling = 1 }, aura = BonusLogic.frostOf(s) })
		t.expect(close(st.cooling, 0.15 + 0.04 + 0.06)).toBe(true)
		-- offered in a trade: the talents and the Frost aura count for nothing
		local o = compute(p, { badger = true, rhino = true, pup = true })
		t.expect(o.totals.cooling or 0).toBe(0)
		t.expect(close(o.totals.heat or 0, 0.15)).toBe(true) -- the huddle still follows
		t.expect(BonusLogic.frostOf(o)).toBe(0)
		-- two Frost aura followers: the strongest applies, never a sum (Beluga, Legendary, s 2: +8 %)
		p.pets.whale = rec("beluga", 1)
		p.followers = { "pup", "whale" }
		local two = compute(p)
		t.expect(two.skills.frostAura.uid).toBe("whale")
		t.expect(close(BonusLogic.frostOf(two), 0.08)).toBe(true)
		t.expect(two.lines.pup.st).toBe("off")
		t.expect(two.lines.whale.st).toBe("on")
	end)

	t.test("OVH-03-AC1 stats are fixed at the attempt's start (one read in Ice.startAttempt)", function()
		local ice = source("src/server/Systems/Ice.luau", { "ServerScriptService", "Server", "Systems", "Ice" })
		local bonuses =
			source("src/server/Systems/Bonuses.luau", { "ServerScriptService", "Server", "Systems", "Bonuses" })
		if not ice or not bonuses then
			t.skip("needs the sources (Studio plugin context or the offline runner)")
		end
		local i = ice :: string
		t.expect(count(i, "Overheat.toolFor(")).toBe(1)
		local start = string.match(i, "local function startAttempt%((.-)\nend") or ""
		t.expect(string.find(start, "Overheat.toolFor(", 1, true) ~= nil).toBe(true)
		-- the source is the one Bonuses sets: rows, pets and the Frost aura near the player
		local b = bonuses :: string
		t.expect(string.find(b, "Overheat.setStatsSource(Bonuses.toolStats)", 1, true) ~= nil).toBe(true)
		-- a tool keeps the numbers it was made with: a later source change does not reach it
		local stats = ToolStatsLogic.fromSources({ levels = { cooling = 4 } })
		local tool = OverheatLogic.tool({ zone = "coral", ratio = 1, stats = stats })
		stats.cooling = 0
		t.expect(close(tool.cooling, 0.24)).toBe(true)
	end)

	-- OVH-03-AC2 -------------------------------------------------------------------------------------
	t.test("OVH-03-AC2 BuyUpgrade rules: next level only, max 7, zone n + 1, the EconomyData.tool price", function()
		local prices = EconomyData.tool.prices
		t.expect(#prices).toBe(7)
		t.expect(table.concat(EconomyData.tool.zones, ",")).toBe("amber,coral,pine,forge,grotto,polar,sanctum")
		for _, row in ROWS do
			local track = UpgradeLogic.TRACKS[row]
			t.expect(`{track.field}|{track.min}|{track.max}|{track.sink}`).toBe(`{row}|0|7|Tool`)
			t.expect(UpgradeLogic.isKind(row)).toBe(true)
			t.expect(UpgradeLogic.isToolRow(row)).toBe(true)
			for n = 1, 7 do
				t.expect(UpgradeLogic.price(row, n - 1)).toBe(prices[n])
				t.expect(UpgradeLogic.gate(row, n - 1)).toBe(EconomyData.tool.zones[n])
				t.expect(UpgradeLogic.sku(row, n)).toBe(`{row}{n}`)
			end
			t.expect(UpgradeLogic.price(row, 7)).toBe(nil)
			-- in order with every zone and plenty of Coins: 1..7, then max
			local p = profile({ coins = 1e15, zones = zonesUpTo("sanctum") })
			for n = 1, 7 do
				local ok, why, price, nextLevel = UpgradeLogic.check(p, row, n)
				t.expect(`{row} {n} {ok} {why} {price} {nextLevel}`).toBe(`{row} {n} true nil {prices[n]} {n}`)
				p.coins -= price
				t.expect(UpgradeLogic.apply(p, row)).toBe(n)
			end
			-- level 8 (the next one, past 7) and any level after 7: "max level" (§4: 'max')
			local okMax, whyMax = UpgradeLogic.check(p, row, 8)
			t.expect(`{okMax}|{whyMax}`).toBe("false|max level")
			local okMax2, whyMax2 = UpgradeLogic.check(p, row)
			t.expect(`{okMax2}|{whyMax2}`).toBe("false|max level")
			local okMax3, whyMax3 = UpgradeLogic.check(p, row, 7)
			t.expect(`{okMax3}|{whyMax3}`).toBe("false|stale") -- a repeated tap for level 7
			-- skipped and repeated levels are stale; a refusal changes nothing
			local q = profile({ coins = 1e15, zones = zonesUpTo("sanctum") })
			q[row] = 2
			local before = snapshot(q)
			local wrong: { any } = { 2, 4, 0, 1.5, "3" }
			for _, want in wrong do
				local ok, why = UpgradeLogic.check(q, row, want)
				t.expect(`{row} {want} {ok} {why}`).toBe(`{row} {want} false stale`)
			end
			t.expect(snapshot(q)).toBe(before)
			-- before its zone: "zone" (level 2 opens with Coral Tide)
			local z = profile({ coins = 1e15, zones = zonesUpTo("amber") })
			z[row] = 1
			local okZ, whyZ = UpgradeLogic.check(z, row, 2)
			t.expect(`{okZ}|{whyZ}`).toBe("false|zone")
			-- before Amber even level 1 is refused
			local fresh = profile({ coins = 1e15 })
			t.expect(select(2, UpgradeLogic.check(fresh, row, 1))).toBe("zone")
			-- short Coins: refused with the price
			local poor = profile({ coins = prices[1] - 1, zones = zonesUpTo("amber") })
			local okC, whyC, priceC = UpgradeLogic.check(poor, row, 1)
			t.expect(`{okC}|{whyC}|{priceC}`).toBe(`false|not enough coins|{prices[1]}`)
			t.expect(poor.coins).toBe(prices[1] - 1)
		end
		-- the remote's argument spec (a string of at most 16; its contract in Net/Contracts since SAFE-01, rev
		-- 166) takes every row id
		local Contracts = require(
			game:GetService("ServerScriptService"):WaitForChild("Server"):WaitForChild("Net"):WaitForChild("Contracts")
		) :: any
		local kindSpec = Contracts.get("BuyUpgrade").args[1]
		t.expect(`{kindSpec.kind} {kindSpec.maxLength}`).toBe("string 16")
		for _, row in ROWS do
			t.expect(#row <= 16).toBe(true)
		end
	end)

	t.test("OVH-03-AC2 save data: a profile without the rows loads with 0; sanitize clamps to whole 0..7", function()
		t.expect(`{Template.cooling}|{Template.capacity}`).toBe("0|0")
		-- Migrate.run fills every missing field from the template, in place (the load path)
		local d: any = { version = Migrate.CURRENT, coins = 5 }
		Migrate.run(d)
		t.expect(d.precision).toBe(nil)
		t.expect(UpgradeLogic.isToolRow("precision")).toBe(false)
		t.expect(`{d.cooling}|{d.capacity}`).toBe("0|0")
		local bad: any = { version = Migrate.CURRENT, coins = 5 }
		Migrate.run(bad)
		bad.cooling, bad.capacity, bad.precision = 9, -3, 2.5
		local repaired = Migrate.sanitize(bad)
		t.expect(`{bad.cooling}|{bad.capacity}`).toBe("7|0")
		for _, row in ROWS do
			t.expect(table.find(repaired, row) ~= nil).toBe(true)
		end
		local nan: any = { version = Migrate.CURRENT, coins = 5 }
		Migrate.run(nan)
		nan.cooling, nan.capacity, nan.precision = 0 / 0, "x", math.huge
		Migrate.sanitize(nan)
		t.expect(`{nan.cooling}|{nan.capacity}`).toBe("0|0")
		-- valid levels are kept as they are
		local good: any = { version = Migrate.CURRENT, coins = 5 }
		Migrate.run(good)
		good.cooling, good.capacity, good.precision = 7, 0, 3
		local none = Migrate.sanitize(good)
		for _, row in ROWS do
			t.expect(table.find(none, row)).toBe(nil)
		end
		t.expect(`{good.cooling}|{good.capacity}`).toBe("7|0")
	end)

	-- OVH-03-AC3 -------------------------------------------------------------------------------------
	t.test("OVH-03-AC3 rev 106 config: tool talents, Frost aura species, the three huddles", function()
		local want = {
			mosscoat_badger = "cooling",
			gildhorn_stag = "cooling", -- rev 148
			tusk_narwhal = "capacity",
			musk_ox = "capacity",
			ironclad_golem = "capacity", -- rev 148
			kilncoil = "capacity", -- rev 202
			drillhorn = "cooling",
			hypno_chameleon = "cooling",
			glimmeye = "cooling", -- rev 145
			porcupine_grump = "capacity",
			gilled_hellbender = "capacity",
			comet_seal = "emergency",
			halo_unicorn = "emergency",
			shieldhorn = "emergency", -- rev 148
			midnight_puma = "mastery",
			obsidian_drake = "mastery",
			clockwork_centipede = "mastery", -- rev 148
			-- rev 211 (e421f490): the guardians' tool talents
			caldera_titan = "capacity",
			thorn_regent = "capacity",
			moonveil_ray = "cooling",
			aurora_jelly = "cooling",
			pale_crown_wyrm = "emergency",
			sundial_mantis = "mastery",
			veiled_eye = "mastery",
		}
		local tool = 0
		for sp, kind in Talents.BY_SPECIES do
			if Talents.TOOL[kind] then
				tool += 1
				t.expect(`{sp} {kind}`).toBe(`{sp} {want[sp]}`)
			end
		end
		t.expect(tool).toBe(24) -- rev 202 adds Kilncoil; rev 211 the seven guardian tool talents
		for sp, kind in want do
			t.expect(`{sp} {Talents.kindOf(sp)}`).toBe(`{sp} {kind}`)
			t.expect(PetsConfig.byId[sp] ~= nil).toBe(true)
		end
		for _, kind in { "cooling", "capacity", "emergency", "mastery" } do
			t.expect(Talents.TOOL[kind]).toBe(true)
			t.expect(table.find(Talents.KINDS, kind) ~= nil).toBe(true)
			t.expect(type(UiText.petMeta.kind[kind])).toBe("string")
		end
		-- Walrus Pup, Beluga and Princess Boris: Frost aura, no talent
		for _, sp in { "walrus_pup", "beluga", "sir_briar" } do
			t.expect(Talents.kindOf(sp)).toBe(nil)
			t.expect(Abilities.pet[sp] and Abilities.pet[sp].id).toBe("frostAura")
		end
		local frost = Abilities.byId.frostAura
		t.expect(`{frost.kind}|{frost.name}`).toBe("pet|Frost aura")
		t.expect(`{EconomyData.skills.frostAura.coolStep}|{EconomyData.skills.frostAura.radius}`).toBe("0.04|20")
		t.expect(EconomyData.overheat.auraCap).toBe(0.2)
		t.expect(`{Huddles.byId.pondPals.kind}|{Huddles.byId.tidePool.kind}|{Huddles.byId.shellClub.kind}`)
			.toBe("heat|capacity|cooling")
		t.expect(#Huddles.list).toBe(25)
	end)

	-- OVH-03-AC4 (unit) ------------------------------------------------------------------------------
	t.test("OVH-03-AC4 Frost aura reach: 20 studs, the owner included, only the strongest", function()
		local radius = EconomyData.skills.frostAura.radius
		local a = Vector3.new(0, 3, 0)
		local owners = { { pos = a, cooling = 0.08 } }
		t.expect(close(BonusLogic.frostNear(owners, a, radius), 0.08)).toBe(true) -- A itself
		t.expect(close(BonusLogic.frostNear(owners, a + Vector3.new(15, 0, 0), radius), 0.08)).toBe(true) -- B
		t.expect(BonusLogic.frostNear(owners, a + Vector3.new(25, 0, 0), radius)).toBe(0) -- C
		t.expect(close(BonusLogic.frostNear(owners, a + Vector3.new(20, 0, 0), radius), 0.08)).toBe(true) -- edge
		t.expect(BonusLogic.frostNear(owners, nil, radius)).toBe(0) -- no valid position
		-- a second Frost aura near B: only the strongest
		local two = { { pos = a, cooling = 0.08 }, { pos = a + Vector3.new(30, 0, 0), cooling = 0.04 } }
		local b = a + Vector3.new(15, 0, 0)
		t.expect(close(BonusLogic.frostNear(two, b, radius), 0.08)).toBe(true)
		local three = { { pos = a, cooling = 0.04 }, { pos = a + Vector3.new(30, 0, 0), cooling = 0.08 } }
		t.expect(close(BonusLogic.frostNear(three, b, radius), 0.08)).toBe(true)
		-- strength: +4 % x s, at most +20 %; the line says (max) only at the cap
		t.expect(close(BonusLogic.skillValues("frostAura", 2).cooling, 0.08)).toBe(true)
		t.expect(close(BonusLogic.skillValues("frostAura", 9).cooling, 0.2)).toBe(true)
		local v, atMax = BonusLogic.skillLine("frostAura", 4)
		t.expect(`{close(v, 0.16)}|{atMax}`).toBe("true|false")
		t.expect(select(2, BonusLogic.skillLine("frostAura", 5))).toBe(true)
	end)

	t.test("OVH-03-AC4 Frost aura ring: cold blue, at the server's reach, flat and steady on Low effects", function()
		t.expect(SkillFxLogic.frostRadius()).toBe(EconomyData.skills.frostAura.radius)
		local low1, low2 = SkillFxLogic.frostZone(0, true), SkillFxLogic.frostZone(1.7, true)
		t.expect(`{low1.radius}|{low1.transparency == low2.transparency}`).toBe("20|true")
		t.expect(close(low1.inner, 20 - SkillFxLogic.ZONE_WALL)).toBe(true)
		local h, f = SkillFxLogic.HEARTH_COLOR, SkillFxLogic.FROST_COLOR
		t.expect(f.B > f.R and f.B > 0.8).toBe(true) -- cold blue
		t.expect(math.abs(h.R - f.R) + math.abs(h.G - f.G) + math.abs(h.B - f.B) > 0.8).toBe(true)
		-- the controller draws it from the `Frost` attribute, through the same aura path as Hearth
		local client = source(
			"src/client/Controllers/SkillFxController.luau",
			{ "StarterPlayer", "StarterPlayerScripts", "Client", "Controllers", "SkillFxController" }
		)
		if not client then
			t.skip("needs the sources (Studio plugin context or the offline runner)")
		end
		local c = client :: string
		t.expect(
			string.find(
				c,
				'newAura("frostAura", "Frost", "Frost", SkillFxLogic.FROST_COLOR, SkillFxLogic.frostZone)',
				1,
				true
			) ~= nil
		).toBe(true)
		local server =
			source("src/server/Systems/Bonuses.luau", { "ServerScriptService", "Server", "Systems", "Bonuses" })
		t.expect(server ~= nil and string.find(server, 'player:SetAttribute("Frost", frostWant)', 1, true) ~= nil)
			.toBe(true)
	end)

	-- OVH-03-AC5 (text) ------------------------------------------------------------------------------
	t.test("OVH-03-AC5 row lines: hidden before Amber, before -> after, (max), Opens in Coral Tide", function()
		local before = profile({ coins = 1e15 })
		for _, row in ROWS do
			t.expect(UpgradeLogic.card(before, row, nil).hidden).toBe(true)
		end
		for _, kind in { "heater", "beam", "boots", "net", "slot", "bestiary", "follow" } do
			t.expect(UpgradeLogic.card(before, kind, nil).hidden).toBe(false)
		end
		local amber = profile({ coins = 1e15, zones = zonesUpTo("amber") })
		local first = {
			cooling = "Cooling +0% -> +6%",
			capacity = "Overheat limit +0% -> +12%",
		}
		local maxed = {
			cooling = "Cooling +42% (max)",
			capacity = "Overheat limit +84% (max)",
		}
		local titles = { cooling = "Cooling", capacity = "Overheat Limit" }
		for _, row in ROWS do
			local c = UpgradeLogic.card(amber, row, nil)
			t.expect(`{c.hidden}|{c.title}|{c.line}|{c.note}|{c.price}|{c.locked}`)
				.toBe(`false|{titles[row]}|{first[row]}||{EconomyData.tool.prices[1]}|false`)
			-- level 1 bought, Coral locked: the zone, no price, no button
			local locked = profile({ coins = 1e15, zones = zonesUpTo("amber") })
			locked[row] = 1
			local l = UpgradeLogic.card(locked, row, nil)
			t.expect(`{l.line}|{l.price}|{l.locked}|{l.need}`).toBe("Opens in Coral Tide|nil|true|nil")
			-- at 7
			local top = profile({ coins = 0, zones = zonesUpTo("sanctum") })
			top[row] = 7
			local m = UpgradeLogic.card(top, row, nil)
			t.expect(`{m.line}|{m.price}|{m.maxed}`).toBe(`{maxed[row]}|nil|true`)
			-- short Coins: the shortfall under the button
			local poor = profile({ coins = 100, zones = zonesUpTo("amber") })
			t.expect(UpgradeLogic.card(poor, row, nil).need ~= nil).toBe(true)
			-- every line of every level fits the card (the follow row's longest is the reference)
			for n = 0, 7 do
				local p = profile({ coins = 1e15, zones = zonesUpTo("sanctum") })
				p[row] = n
				t.expect(#UpgradeLogic.card(p, row, nil).line <= 32).toBe(true)
			end
		end
	end)

	t.test("OVH-03-AC5 Pets detail lines: the §3 examples, at most 40 characters, bright and grey", function()
		local T = UiText.petMeta
		t.expect(BonusText.line({ k = "cooling", v = 0.05, st = "on" })).toBe("On show: Cooling +5%")
		t.expect(BonusText.line({ k = "capacity", v = 0.16, st = "on" })).toBe("On show: Overheat limit +16%")
		t.expect(BonusText.line({ k = "emergency", v = 0.4, st = "on" })).toBe("On show: Emergency cooling 40%")
		t.expect(BonusText.line({ k = "mastery", v = 0.08, st = "on" })).toBe("On show: Overdrive mastery 8%")
		t.expect(BonusText.line({ k = "frostAura", v = 0.04, st = "on" })).toBe("Following: Frost aura, cooling +4%")
		t.expect(BonusText.counts({ st = "off" })).toBe(false)
		t.expect(BonusText.counts({ st = "max" })).toBe(true)
		-- the Starter-Pack-style line of each tool species at every star, and the Bestiary L4 name
		for sp in Talents.BY_SPECIES do
			local kind = Talents.kindOf(sp)
			if kind and Talents.TOOL[kind] then
				for stars = 1, 5 do
					local line = BonusText.talentLine(sp, stars) :: string
					local withMax = line .. T.max
					t.expect(`{sp} {stars} {#withMax <= BonusText.MAX_LENGTH}`).toBe(`{sp} {stars} true`)
				end
				t.expect(BonusText.bestiary(sp)).toBe(string.format(T.onShow, T.kind[kind]))
			end
		end
		for _, sp in { "walrus_pup", "beluga", "sir_briar" } do
			for stars = 1, 5 do
				local line = BonusText.talentLine(sp, stars) :: string
				t.expect(`{sp} {stars} {#line <= BonusText.MAX_LENGTH}`).toBe(`{sp} {stars} true`)
				t.expect(string.sub(line, 1, #"Following: Frost aura, cooling +"))
					.toBe("Following: Frost aura, cooling +")
			end
			t.expect(BonusText.bestiary(sp)).toBe("Following: Frost aura")
		end
	end)

	-- OVH-03-AC2 engine --------------------------------------------------------------------------------
	t.test("OVH-03-AC2 engine: BuyUpgrade spends through Wallet with sink Tool, sku <row><n>, saves", function()
		local p = QaTarget.player()
		if not RunService:IsRunning() or not p then
			t.skip("needs Play with a player")
		end
		local player = p :: Player
		local Server = ServerScriptService:WaitForChild("Server")
		local Upgrades = require(Server.Systems.Upgrades) :: any
		local Wallet = require(Server.Systems.Wallet) :: any
		local Overheat = require(Server.Systems.Overheat) :: any
		local PlayerData = require(Server.Data.PlayerData) :: any
		local Analytics = require(Server.Analytics) :: any
		local prof = PlayerData.get(player)
		t.expect(prof ~= nil).toBe(true)
		local saved = {
			coins = prof.coins,
			zones = table.clone(prof.zones),
			cooling = prof.cooling,
			capacity = prof.capacity,
		}
		PlayerData.markQA(player)
		local calls = {}
		Analytics.setBackend({
			onboarding = function() end,
			economy = function(_player, flow, _currency, amount, _balance, transactionType, sku)
				table.insert(calls, { flow = flow, amount = amount, type = transactionType, sku = sku })
			end,
			custom = function() end,
		})
		local saves = PlayerData.saveRequests(player)
		local ok, err = pcall(function()
			local prices = EconomyData.tool.prices
			table.clear(prof.zones)
			for id, v in zonesUpTo("amber") do
				prof.zones[id] = v
			end
			prof.cooling, prof.capacity = 0, 0
			Wallet.setForQA(player, prices[1] - 1)
			t.expect(`{select(2, Upgrades.buy(player, "cooling", 1))}`).toBe("not enough coins")
			Wallet.setForQA(player, prices[1] + prices[2])
			t.expect(`{select(2, Upgrades.buy(player, "cooling", 2))}`).toBe("stale")
			t.expect((Upgrades.buy(player, "cooling", 1))).toBe(true)
			t.expect(prof.cooling).toBe(1)
			t.expect(prof.coins).toBe(prices[2])
			t.expect(PlayerData.saveRequests(player)).toBe(saves + 1) -- saved at once
			t.expect(`{select(2, Upgrades.buy(player, "cooling", 1))}`).toBe("stale") -- a double tap
			t.expect(`{select(2, Upgrades.buy(player, "cooling", 2))}`).toBe("zone") -- Coral locked
			t.expect(prof.coins).toBe(prices[2])
			t.expect(prof.cooling).toBe(1)
			local sinks = {}
			for _, c in calls do
				if c.flow == "sink" then
					table.insert(sinks, `{c.type}/{c.sku}/{c.amount}`)
				end
			end
			t.expect(table.concat(sinks, ",")).toBe(`Tool/cooling1/{prices[1]}`)
			-- the next attempt's tool reads the new level (+6 % Cooling, pets and aura aside)
			local st = Overheat.statsOf(player)
			t.expect(st.cooling >= 0.06 - 1e-9).toBe(true)
			-- level 7 by QA, then max
			t.expect(Upgrades.setForQA(player, "capacity", 7)).toBe(true)
			Wallet.setForQA(player, 1e15)
			t.expect(`{select(2, Upgrades.buy(player, "capacity"))}`).toBe("max level")
			t.expect(prof.coins).toBe(1e15)
		end)
		Analytics.setBackend(nil)
		table.clear(prof.zones)
		for id, v in saved.zones do
			prof.zones[id] = v
		end
		prof.cooling, prof.capacity = saved.cooling, saved.capacity
		Wallet.setForQA(player, saved.coins)
		if not ok then
			error(err, 0)
		end
	end)

	-- OVH-03-AC4 engine ------------------------------------------------------------------------------
	t.test("OVH-03-AC4 engine: Frost aura for A and B at 15 studs, not C at 25; fixed per attempt", function()
		if not RunService:IsRunning() or not RunService:IsStudio() then
			t.skip("needs mock Studio Play")
		end
		local list: { Player } = QaTarget.participants()
		local Server = ServerScriptService:WaitForChild("Server")
		local PlayerData = require(Server.Data.PlayerData) :: any
		if #list ~= 3 or #game:GetService("Players"):GetPlayers() ~= 3 or not PlayerData.USE_MOCK then
			t.skip("needs isolated mock Play: runTests(A, Ovh03.spec, B, C)")
		end
		local A, B, C = list[1], list[2], list[3]
		local Bonuses = require(Server.Systems.Bonuses) :: any
		local Movement = require(Server.Systems.Movement) :: any
		local Overheat = require(Server.Systems.Overheat) :: any
		local pivots: { [Player]: CFrame } = {}
		local budgets: { [Player]: number? } = {}
		for _, p in list do
			local char = p.Character
			if not char or not char:FindFirstChild("HumanoidRootPart") or not PlayerData.get(p) then
				t.skip("needs three ready testers")
			end
			pivots[p] = (char :: Model):GetPivot()
			budgets[p] = Movement.budget(p)
		end
		if Bonuses.withheldForQA(A) or Bonuses.state(B).skills.frostAura or Bonuses.state(C).skills.frostAura then
			t.skip("needs one isolated Frost aura owner")
		end
		local prof = PlayerData.get(A)
		local pets, followers, slots, huddles = prof.pets, prof.followers, prof.followSlots, prof.huddles
		local function place(p: Player, cf: CFrame)
			(p.Character :: Model):PivotTo(cf)
			Movement.reset(p, budgets[p], true)
		end
		PlayerData.markQA(A)
		Bonuses.quietForQA(A, true)
		local ok, err = pcall(function()
			-- No grant or yield: the aura reader needs only a follower. Avoid album
			-- writes, deferred achievements, inventory publishes and reward grants.
			prof.pets = table.clone(pets)
			local uid = "qa-frost"
			prof.pets[uid] = { id = uid, sp = "beluga", stars = 1 }
			prof.followSlots = math.max(slots, 1)
			prof.followers = { uid }
			prof.huddles = PlayerData.deepCopy(huddles)
			Bonuses.recompute(A)
			t.expect(A:GetAttribute("Frost")).toBe(2)
			Movement.reset(A, budgets[A], true)
			place(B, pivots[A] * CFrame.new(15, 0, 0))
			place(C, pivots[A] * CFrame.new(25, 0, 0))
			local function near(a: number, b: number): boolean
				return math.abs(a - b) <= 1e-6
			end
			t.expect(near(Bonuses.frostNear(A), 0.08)).toBe(true)
			t.expect(near(Bonuses.frostNear(B), 0.08)).toBe(true)
			t.expect(Bonuses.frostNear(C)).toBe(0)
			-- A started attempt keeps its tool. The next one uses B's own cooling
			-- again, even when only part of the aura fit below the cap.
			local b0 = Bonuses.toolStats(B).cooling
			local attempt = Overheat.toolFor(B, "coral", "biome", 1, false)
			place(B, pivots[A] * CFrame.new(40, 0, 0))
			t.expect(Bonuses.frostNear(B)).toBe(0)
			local nextTool = Overheat.toolFor(B, "coral", "biome", 1, false)
			t.expect(near(attempt.cooling, b0)).toBe(true)
			t.expect(near(nextTool.cooling, Bonuses.toolStats(B).cooling)).toBe(true)
			t.expect(near(b0, math.min(nextTool.cooling + 0.08, EconomyData.overheat.caps.cooling))).toBe(true)
		end)
		prof.pets, prof.followers, prof.followSlots = pets, followers, slots
		for pl, cf in pivots do
			place(pl, cf)
		end
		local restored, why = pcall(Bonuses.recompute, A)
		prof.huddles = huddles
		Bonuses.quietForQA(A, false)
		if not ok then
			error(err, 0)
		end
		if not restored then
			error(why, 0)
		end
	end)
end
