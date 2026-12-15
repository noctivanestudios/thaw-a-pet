--!strict
-- ACH-01-AC3 and ZON-03-AC2 engine tests (GAME_SPEC R28, R23; spec rev 111): Systems/Achievements in
-- the live server. Needs Play with a player and the server's module state: run with
-- ServerStorage.QA:Invoke("runTests", userId, "AchievementsEngine") (t.skip otherwise). Every test
-- marks the profile as QA (the session rolls it back) and the player as a test fixture (payouts logged
-- "[achievements][test]", toasts carry `test`), and puts back what it changed.
--
-- * ZON-03-AC2: a version 3 profile with a done and a partly counted Field Note reloads through the real
--   load path as version 4: the done note is a done zone row and pays nothing again; birch.catch5 at 3
--   of 5 completes after 2 more granted catches, paid once (Milestone, sku = the id) with one
--   AchievementDone; no remote reaches the system (rev 128: no paid or bound prize exists any more).
-- * ACH-01-AC3: one step below a Coins tier, a title tier, a found12 tier (rev 151: Income Rush, was an
--   Ember), a decor tier and the Pack Leader Income Rush tier (spec rev 168: was Week of Thaws, removed
--   with the daily reward), each completes once with its reward (Wallet Milestone; Titles +
--   TitleUnlocked; style; boosts.incomeUntil from the later of now and its end, so Pack Leader's 15 min
--   go on after found12's 10); two at once share one toast; a
--   duplicated event and a rejoin complete nothing again; a Wallet refusal leaves the row one short.

local QaTarget = require(script.Parent.QaTarget) :: any
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net) :: any
local AchievementsConfig = require(Shared.Config.Achievements) :: any
local AchievementLogic = require(Shared.Logic.AchievementLogic) :: any
local PetsConfig = require(Shared.Config.Pets) :: any
local Archetypes = require(Shared.Config.Archetypes) :: any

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

-- A species of `zone` that completes no species rule (no twist, not a Blinker, no conditions).
local function plainSpecies(zone: string): string
	for _, sp in PetsConfig.byBiome[zone] do
		if sp.twist == nil and sp.conditions == nil and Archetypes.forSpecies(sp) ~= "phantom" then
			return sp.id
		end
	end
	error(`no plain species in {zone}`)
end

local KEPT = {
	"version",
	"speciesRecords",
	"earnedItems",
	"earnedStats",
	"coins",
	"zones",
	"achievements",
	"style",
	"titles",
	"stats",
	"album",
	"huddles",
	"milestones",
	"ftue",
	"collector",
	"pets",
	"exhibit",
	"boosts",
	"emberZones",
	"followSlots",
	"bestiaryLevel",
}

return function(t: any)
	local function setup(): (Player, any)
		local p = QaTarget.player()
		if not RunService:IsRunning() or not p then
			t.skip("needs Play with a player")
		end
		local Server = ServerScriptService:WaitForChild("Server")
		local S = {
			PlayerData = require(Server.Data.PlayerData) :: any,
			Exhibit = require(Server.Systems.Exhibit) :: any,
			Bonuses = require(Server.Systems.Bonuses) :: any,
			Rewards = require(Server.Systems.Rewards) :: any,
			Pets = require(Server.Systems.Pets) :: any,
			Achievements = require(Server.Systems.Achievements) :: any,
			Titles = require(Server.Systems.Titles) :: any,
			Analytics = require(Server.Analytics) :: any,
		}
		if not S.PlayerData.get(p) then
			t.skip("needs a loaded profile")
		end
		return p :: Player, S
	end

	-- Keeps what the tests change and puts it back into the player's current profile (a reload makes a
	-- new table).
	local function keep(p: Player, S: any): () -> ()
		S.Achievements.fixtureForQA(p, true)
		local prof = S.PlayerData.get(p)
		local saved: { [string]: any } = {}
		for _, k in KEPT do
			saved[k] = deepCopy(prof[k])
		end
		return function()
			local now = S.PlayerData.get(p)
			if now then
				for _, k in KEPT do
					now[k] = deepCopy(saved[k])
				end
				-- Clear bonuses cached from the temporary album before the next achievement scan.
				S.Bonuses.recompute(p)
				S.Exhibit.refresh(p)
			end
			S.Achievements.fixtureForQA(p, false)
		end
	end

	-- Captures Milestone payouts and the custom events of this spec.
	local function capture(S: any): any
		local log = { milestone = {} :: { string }, coins = 0, done = {} :: { string }, titles = {} :: { string } }
		local f1 = Enum.AnalyticsCustomFieldKeys.CustomField01.Name
		S.Analytics.setBackend({
			onboarding = function()
				return true
			end,
			economy = function(_player: any, flow: string, _c: any, amount: number, _b: any, kind: string, sku: string)
				if flow == "source" and kind == "Milestone" and AchievementsConfig.byId[sku] then
					table.insert(log.milestone, sku)
					log.coins += amount
				end
			end,
			custom = function(_player: any, name: string, value: any, fields: any)
				if name == "AchievementDone" then
					table.insert(log.done, `{if fields then fields[f1] else "?"}:{value}`)
				elseif name == "TitleUnlocked" then
					table.insert(log.titles, if fields then fields[f1] else "?")
				end
			end,
		})
		return log
	end

	local function count(list: { string }, want: string): number
		local n = 0
		for _, v in list do
			n += if v == want then 1 else 0
		end
		return n
	end

	local function grant(p: Player, S: any, roll: any, biome: string, made: { string }): any
		local prize = S.Rewards.create(p, roll, "qa")
		prize.biome = biome
		t.expect(S.Rewards.grant(prize)).toBe(true)
		if prize.record then
			table.insert(made, prize.record.id)
		end
		return prize
	end

	local function cleanup(p: Player, S: any, made: { string })
		S.Analytics.setBackend(nil)
		local prof = S.PlayerData.get(p)
		for _, id in made do
			if prof and prof.pets[id] then
				S.Pets.remove(p, id)
			end
		end
		task.wait()
	end

	t.test("ACH-01 engine: no remote reaches achievements or secrets", function()
		setup()
		for _, list in { Net.EVENTS, Net.FUNCTIONS } do
			for k, v in list do
				local name = if type(k) == "string" then k else tostring(v)
				t.expect(
					`{name}:{string.find(string.lower(name), "achiev") ~= nil or string.find(
						string.lower(name),
						"secret"
					) ~= nil}`
				).toBe(`{name}:false`)
			end
		end
	end)

	t.test("ZON-03-AC2 engine: a version 3 profile loads as version 4; partial counts continue, paid once", function()
		local p, S = setup()
		local restore = keep(p, S)
		local made: { string } = {}
		local log = capture(S)
		local ok, err = pcall(function()
			S.PlayerData.markQA(p)
			local prof = S.PlayerData.get(p)
			-- the version 3 shape: Field Notes fields, no achievements, style or dailyClaims
			prof.version = 3
			prof.notes = { ["birch.medium"] = true }
			prof.noteCounts = { ["birch.catch5"] = 3 }
			prof.achievements = nil
			prof.style = nil
			prof.stats.dailyClaims = nil
			prof.zones = { birch = true }
			local reloaded = S.PlayerData.reloadForQA(p)
			t.expect(reloaded ~= nil).toBe(true)
			S.Achievements.fixtureForQA(p, true)
			t.expect(reloaded.version).toBe(7)
			t.expect(reloaded.notes).toBe(nil)
			t.expect(reloaded.noteCounts).toBe(nil)
			t.expect(reloaded.achievements.done["birch.medium"]).toBe(1)
			t.expect(reloaded.achievements.counts["birch.catch5"]).toBe(3)
			t.expect(reloaded.stats.dailyClaims).toBe(0)
			t.expect(reloaded.style.beam).toBe("")
			t.expect(waitFor(function()
				return reloaded.achievements.backfilled == true
			end, 3)).toBe(true)
			-- a medium block again: the migrated note pays nothing; two catches complete birch.catch5
			local roll = { sp = "birch_fawn", rarity = "common", sz = 1, va = "normal", cls = "medium", sk = 4 }
			grant(p, S, table.clone(roll), "birch", made)
			t.expect(waitFor(function()
				return reloaded.achievements.counts["birch.catch5"] == 4
			end, 3)).toBe(true)
			grant(p, S, table.clone(roll), "birch", made)
			t.expect(waitFor(function()
				return AchievementLogic.isDone(reloaded, "birch.catch5")
			end, 3)).toBe(true)
			task.wait(0.3)
			t.expect(table.concat(log.milestone, ",")).toBe("birch.catch5")
			t.expect(log.coins).toBe(AchievementLogic.coins(AchievementsConfig.byId["birch.catch5"]))
			t.expect(count(log.done, "birch.catch5:1")).toBe(1)
			t.expect(count(log.done, "birch.medium:1")).toBe(0)
		end)
		cleanup(p, S, made)
		restore()
		if not ok then
			error(err, 0)
		end
	end)

	t.test("ACH-01-AC3 engine: Coins, title, decor and Income Rush tiers complete once (rev 151: no Ember)", function()
		local p, S = setup()
		local restore = keep(p, S)
		local made: { string } = {}
		local log = capture(S)
		local ok, err = pcall(function()
			S.PlayerData.markQA(p)
			local prof = S.PlayerData.get(p)
			local coral = PetsConfig.byBiome.coral
			-- one step below each tier
			prof.zones = { birch = true, amber = true, coral = true }
			prof.achievements =
				{ done = {}, counts = { ["birch.catch5"] = 4, ["coral.shell5"] = 4 }, steps = {}, backfilled = true }
			prof.style = { beams = {}, beam = "", decor = {}, shown = {} }
			prof.titles = { owned = {}, equipped = "", backfilled = true }
			local stats = deepCopy(prof.stats)
			for k, v in stats do
				stats[k] = if type(v) == "number" then 0 elseif type(v) == "table" then {} else v
			end
			prof.stats = stats
			-- An existing level 4 would immediately grant Deep Research on the first
			-- catch after clearing achievements, changing the found12 reward baseline.
			prof.bestiaryLevel = 3
			prof.followSlots = 4 -- Pack Leader one below (5 follow slots)
			prof.album = {}
			for i = 1, 11 do
				prof.album[coral[i].id] = { d = true, v = { normal = true } }
			end
			prof.emberZones = {}
			prof.boosts = { heatUntil = 0, incomeUntil = 0 }
			prof.earnedItems = {}
			prof.earnedStats = { got = {}, used = {}, admin = {}, removed = {} }
			local toasts0 = #S.Achievements.toasts(p)

			-- Coins + title: one catch completes birch.catch5 (+30) and First Thaw (gen.freed tier 1)
			local roll = { sp = plainSpecies("birch"), rarity = "common", sz = 1, va = "normal", cls = "small", sk = 4 }
			grant(p, S, table.clone(roll), "birch", made)
			t.expect(waitFor(function()
				return AchievementLogic.isDone(prof, "birch.catch5") and prof.titles.owned.firstThaw == true
			end, 3)).toBe(true)
			task.wait(0.3)
			t.expect(count(log.milestone, "birch.catch5")).toBe(1)
			t.expect(count(log.titles, "firstThaw")).toBe(1)
			t.expect(count(log.done, "birch.catch5:1")).toBe(1)
			t.expect(count(log.done, "gen.freed:1")).toBe(1)
			-- the same catch again: nothing completes or pays twice
			grant(p, S, table.clone(roll), "birch", made)
			task.wait(0.3)
			t.expect(count(log.milestone, "birch.catch5")).toBe(1)
			t.expect(count(log.titles, "firstThaw")).toBe(1)
			t.expect(count(log.done, "gen.freed:1")).toBe(1)

			-- two at once: one shell catch completes coral.shell (Coins) and coral.shell5 (decor); one toast
			local toastsBefore = #S.Achievements.toasts(p)
			local shellCatch = {
				kind = "catch",
				zone = "coral",
				sp = plainSpecies("coral"),
				rarity = "common",
				cls = "small",
				shell = true,
			}
			local ids = S.Achievements.record(p, shellCatch)
			table.sort(ids)
			t.expect(table.concat(ids, ",")).toBe("coral.shell,coral.shell5")
			task.wait(0.2)
			local toasts = S.Achievements.toasts(p)
			t.expect(#toasts - toastsBefore).toBe(1)
			t.expect(toasts[#toasts]).toBe(2)
			t.expect(count(log.milestone, "coral.shell")).toBe(1)
			t.expect(prof.style.decor.shellPile).toBe(true)
			t.expect(prof.style.shown.S3).toBe("shellPile")
			-- duplicated event: nothing again
			t.expect(#S.Achievements.record(p, shellCatch)).toBe(0)

			-- rev 151 (was an Ember): the 12th Coral species found adds a 10 min Income Rush
			grant(
				p,
				S,
				{ sp = coral[12].id, rarity = coral[12].rarity, sz = 1, va = "normal", cls = "small", sk = 4 },
				"coral",
				made
			)
			t.expect(waitFor(function()
				return AchievementLogic.isDone(prof, "coral.found12")
			end, 3)).toBe(true)
			t.expect(prof.boosts.incomeUntil).toBe(0)
			t.expect(prof.earnedItems.incomeRush10).toBe(1)
			t.expect(next(prof.emberZones)).toBe(nil)
			t.expect(count(log.done, "coral.found12:1")).toBe(1)

			-- Income Rush: the 5th follow slot (Pack Leader) adds a 15 min item
			-- (spec rev 168: was the 7th Daily claim, Week of Thaws)
			prof.followSlots = 5
			local packIds = S.Achievements.check(p)
			t.expect(table.find(packIds, "gen.pack") ~= nil).toBe(true)
			t.expect(AchievementLogic.isDone(prof, "gen.pack")).toBe(true)
			t.expect(prof.boosts.incomeUntil).toBe(0)
			t.expect(prof.earnedItems.incomeRush15).toBe(1)
			t.expect(count(log.done, "gen.pack:1")).toBe(1)

			prof.bestiaryLevel = 4
			local researchIds = S.Achievements.check(p)
			t.expect(table.find(researchIds, "gen.research") ~= nil).toBe(true)
			t.expect(AchievementLogic.isDone(prof, "gen.research")).toBe(true)
			t.expect(prof.boosts.incomeUntil).toBe(0)
			t.expect(prof.earnedItems.incomeRush15).toBe(2)
			S.Achievements.check(p)
			t.expect(count(log.done, "gen.research:1")).toBe(1)
			t.expect(prof.boosts.incomeUntil).toBe(0)
			t.expect(prof.earnedItems.incomeRush15).toBe(2)

			-- one toast per batch, never empty; the fixture marks them as tests
			for i = toasts0 + 1, #S.Achievements.toasts(p) do
				t.expect(S.Achievements.toasts(p)[i] >= 1).toBe(true)
			end
		end)
		cleanup(p, S, made)
		restore()
		if not ok then
			error(err, 0)
		end
	end)

	t.test("ACH-01-AC3 engine: earned Rush items once per tier, never auto-activated on v6", function()
		local p, S = setup()
		if not RunService:IsStudio() or not S.PlayerData.USE_MOCK then
			t.skip("requires an in-memory Studio profile")
		end
		local restore = keep(p, S)
		local ok, err = pcall(function()
			local prof = S.PlayerData.get(p)
			-- Exercise the R48 schema in one synchronous mock check. Do not
			-- migrate a profile or change the store's active schema.
			prof.version = 6
			prof.earnedItems = {}
			prof.earnedStats = { got = {}, used = {}, removed = {}, admin = {} }
			prof.boosts = { incomeUntil = 12345, heatUntil = 0 }
			prof.zones = { birch = true, amber = true, coral = true }
			prof.album = {}
			for i = 1, 12 do
				prof.album[PetsConfig.byBiome.coral[i].id] = { d = true, v = { normal = true } }
			end
			prof.achievements = { done = {}, counts = {}, steps = {}, backfilled = true }
			prof.bestiaryLevel = 4
			prof.followSlots = 4
			prof.exhibit = {}
			local granted = S.Achievements.check(p, true)
			t.expect(table.find(granted, "coral.found12") ~= nil).toBe(true)
			t.expect(table.find(granted, "gen.research") ~= nil).toBe(true)
			S.Achievements.check(p, true)
			t.expect(prof.earnedItems.incomeRush10).toBe(1)
			t.expect(prof.earnedItems.incomeRush15).toBe(1)
			t.expect(prof.earnedStats.got.incomeRush10).toBe(1)
			t.expect(prof.earnedStats.got.incomeRush15).toBe(1)
			t.expect(prof.boosts.incomeUntil).toBe(12345)
			local systems = ServerScriptService.Server.Systems
			local sync = require(systems.Sync) :: any
			local shop = require(Shared.Logic.ShopLogic) :: any
			local function checkChip(active: boolean)
				local snap = sync.snapshot(p)
				t.expect(snap.perks.incomeRush).toBe(active)
				local chips = shop.boostChips({ now = os.time(), restricted = false, boosts = snap.boosts })
				t.expect(#chips).toBe(if active then 1 else 0)
				if active then
					t.expect(chips[1].id).toBe("incomeRush")
				end
			end
			checkChip(false)
			t.expect((require(systems.Vouchers) :: any).use(p, "incomeRush10")).toBe(true)
			checkChip(true)
			t.expect(prof.earnedItems.incomeRush10).toBe(nil)
			t.expect(prof.earnedItems.incomeRush15).toBe(1)
		end)
		restore()
		if not ok then
			error(err, 0)
		end
	end)

	t.test("ACH-01-AC3 engine: a Wallet refusal leaves the row one short; a rejoin completes nothing again", function()
		local p, S = setup()
		local restore = keep(p, S)
		local made: { string } = {}
		local log = capture(S)
		local ok, err = pcall(function()
			S.PlayerData.markQA(p)
			local prof = S.PlayerData.get(p)
			prof.zones = { birch = true }
			prof.achievements = { done = {}, counts = { ["birch.catch5"] = 4 }, steps = {}, backfilled = true }
			local e = { kind = "catch", zone = "birch", sp = "birch_fawn", rarity = "common", cls = "small", grade = 2 }
			-- Wallet.add refuses (nil) without the stats counter: nothing marked, one event short
			local stats = prof.stats
			prof.stats = nil
			local none = S.Achievements.record(p, e)
			prof.stats = stats
			t.expect(#none).toBe(0)
			t.expect(AchievementLogic.isDone(prof, "birch.catch5")).toBe(false)
			t.expect(prof.achievements.counts["birch.catch5"]).toBe(4)
			t.expect(count(log.milestone, "birch.catch5")).toBe(0)
			-- the next event that counts completes and pays it, once
			local ids = S.Achievements.record(p, e)
			t.expect(table.concat(ids, ",")).toBe("birch.catch5")
			t.expect(count(log.milestone, "birch.catch5")).toBe(1)
			-- rejoin: the mark is saved; the same event completes nothing again
			local reloaded = S.PlayerData.reloadForQA(p)
			S.Achievements.fixtureForQA(p, true)
			t.expect(reloaded.achievements.done["birch.catch5"]).toBe(1)
			t.expect(#S.Achievements.record(p, e)).toBe(0)
			task.wait(0.3)
			t.expect(count(log.milestone, "birch.catch5")).toBe(1)
			t.expect(count(log.done, "birch.catch5:1")).toBe(1)
		end)
		cleanup(p, S, made)
		restore()
		if not ok then
			error(err, 0)
		end
	end)
end
