--!strict
-- Pet meta engine tests (TAL-01-AC3/AC4, SKL-01-AC2/AC3/AC4/AC6/AC8, HDL-01-AC2/AC4/AC6): live paths on the QA
-- player in Studio Play (Systems/Bonuses, Exhibit, Pets, Guard). Offline (tools/sim) they skip; the
-- pure rules are in tests/PetMeta.spec. Each test restores the profile it changed.

local QaTarget = require(script.Parent.QaTarget) :: any
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local StatLogic = require(Shared.Logic.StatLogic) :: any
local BonusLogic = require(Shared.Logic.BonusLogic) :: any
local EconomyLogic = require(Shared.Logic.EconomyLogic) :: any

type Env = { p: Player, qa: BindableFunction, server: any }

local function env(t: any): Env
	local ok, e = pcall(function()
		return {
			p = QaTarget.player(),
			qa = game:GetService("ServerStorage"):FindFirstChild("QA"),
			running = game:GetService("RunService"):IsRunning(),
			server = game:GetService("ServerScriptService"):FindFirstChild("Server"),
		}
	end)
	if not ok or not e.running or not e.p or not e.qa or not e.server then
		t.skip("needs Play with a player")
	end
	return { p = e.p, qa = e.qa, server = e.server }
end

-- Runs `body` on the QA profile and restores pets, exhibit, followers, slots, album, huddles, coins and
-- the collector afterwards, whatever happens. The whole run is quiet (Bonuses.quietForQA, re-check
-- 2026-12-05): the test data's huddle cards, `huddles` views and huddle analytics never reach the
-- client or analytics, so a test no longer spends the client's once-per-session card for a huddle
-- (the stray Burrow Buddies card that then hid the real Tide Pool card). Returns the huddles whose
-- cards were held back.
-- G1 F-1 (closing fix 2026-12-10): the granted test pets find species, and the Achievements check that
-- follows can complete tiers whose rewards write the profile (an Income Rush in `boosts`, titles,
-- style, counts). Those fields are put back too, and the run is an Achievements test fixture (payouts
-- logged "[achievements][test]", the toast carries `test`, as tests/AchievementsEngine.spec), so a run
-- leaves no Income Rush behind and every run starts from the same profile.
local KEPT = {
	"achievements",
	"boosts",
	"titles",
	"style",
	"stats",
	"earnedItems",
	"earnedStats",
	"speciesRecords",
	"bestiaryLevel",
}

local function withProfile(t: any, body: (Env, any, any) -> ()): { string }
	local e = env(t)
	local Server = e.server
	local PlayerData = require(Server.Data.PlayerData) :: any
	local RateLimit = require(Server.Net.RateLimit) :: any
	local Exhibit = require(Server.Systems.Exhibit) :: any
	local Bonuses = require(Server.Systems.Bonuses) :: any
	local Achievements = require(Server.Systems.Achievements) :: any
	local Sync = require(Server.Systems.Sync) :: any
	local profile = PlayerData.get(e.p)
	t.expect(profile ~= nil).toBe(true)
	PlayerData.markQA(e.p)
	RateLimit.clear(e.p)
	local saved = {
		pets = PlayerData.deepCopy(profile.pets),
		exhibit = PlayerData.deepCopy(profile.exhibit),
		followers = table.clone(profile.followers),
		followSlots = profile.followSlots,
		album = PlayerData.deepCopy(profile.album),
		huddles = PlayerData.deepCopy(profile.huddles or {}),
		coins = profile.coins,
		collector = PlayerData.deepCopy(profile.collector),
	}
	local kept: { [string]: any } = {}
	for _, k in KEPT do
		kept[k] = PlayerData.deepCopy(profile[k])
	end
	Achievements.fixtureForQA(e.p, true)
	Bonuses.quietForQA(e.p, true)
	local ok, err = pcall(function()
		body(e, profile, Bonuses)
	end)
	profile.pets = saved.pets
	table.clear(profile.exhibit)
	for k, v in saved.exhibit do
		profile.exhibit[k] = v
	end
	profile.followers = saved.followers
	profile.followSlots = saved.followSlots
	profile.album = saved.album
	profile.huddles = saved.huddles
	profile.coins = saved.coins
	profile.collector = saved.collector
	for _, k in KEPT do
		profile[k] = kept[k]
	end
	Exhibit.refresh(e.p)
	-- the profile is the player's own again: loud from here (its views equal the ones the client kept)
	local held = Bonuses.quietForQA(e.p, false)
	Bonuses.recompute(e.p)
	Achievements.fixtureForQA(e.p, false)
	-- Pets.grant already sent add deltas. The state snapshot excludes the
	-- collection, so undo those deltas even if the fixture body failed.
	Sync.petsFull(e.p)
	Sync.markDirty(e.p) -- the boost chips and achievement rows the client shows match the restored profile
	if not ok then
		error(err, 0)
	end
	return held
end

local function grant(Server: any, p: Player, sp: string, stars: number?): any
	local Pets = require(Server.Systems.Pets) :: any
	local r = Pets.grant(p, { sp = sp, sz = 1, va = "normal" }, "qa")
	assert(r, `grant {sp}`)
	r.stars = stars or 1
	return r
end

-- F-h (two-client Studio batch 2026-12-09): the talent species were a hard-coded list and went stale when
-- a species changed kind (rev 106: Mosscoat Badger went from Collector to Cooling, so the collector cap
-- grew by its 0.05 Cooling value as minutes). Per kind the test now takes a species Config/Talents gives
-- that kind: in the catalogue (not shelved), in no huddle where one exists (a huddle on show would add to
-- the kind), the weakest at 1 star (no kind cap comes near), then by id; the expected values below come
-- from BonusLogic.talentOf, never from pinned percentages.
local function speciesFor(Server: any, kind: string): string
	local Talents = require(Shared.Config.Talents) :: any
	local PetsConfig = require(Shared.Config.Pets) :: any
	local Huddles = require(Server.PetMeta.Huddles) :: any
	local free: { string }, all: { string } = {}, {}
	for sp, k in Talents.BY_SPECIES do
		if k == kind and PetsConfig.listed(sp) ~= nil then
			table.insert(all, sp)
			if Huddles.bySpecies[sp] == nil then
				table.insert(free, sp)
			end
		end
	end
	local list = if #free > 0 then free else all
	assert(#list > 0, `no catalogue species has the talent {kind}`)
	local function value(sp: string): number
		return BonusLogic.talentOf({ sp = sp, stars = 1 })
	end
	table.sort(list, function(a: string, b: string): boolean
		local va, vb = value(a), value(b)
		if va ~= vb then
			return va < vb
		end
		return a < b
	end)
	return list[1]
end

return function(t: any)
	t.test(
		"TAL-01-AC3 engine: talents on show narrow the lines, speed the net, pay more Coins after the x6 cap, raise the collector cap; ExhibitRemove drops them within 1 s",
		function()
			withProfile(t, function(e, profile, Bonuses)
				local Server = e.server
				local Exhibit = require(Server.Systems.Exhibit) :: any
				local Ice = require(Server.Systems.Ice) :: any
				local Perks = require(Server.Systems.Perks) :: any
				local Rewards = require(Server.Systems.Rewards) :: any
				local Album = require(Server.Systems.Album) :: any
				local Guard = require(Server.Net.Guard) :: any
				local RateLimit = require(Server.Net.RateLimit) :: any
				local PetsConfig = require(Shared.Config.Pets) :: any
				local IceLogic = require(Shared.Logic.IceLogic) :: any
				local function near(a: number, b: number): boolean
					return math.abs(a - b) <= 1e-9 * math.max(1, math.abs(b))
				end
				-- a Common catch's reward: thaw Coins x the capped coin multiplier x catch Coins (Rewards)
				local prize = { owner = e.p, roll = { sp = "puddlehop", sz = 1, va = "normal" } }
				local function measure(): { [string]: number }
					local perks = Perks.get(e.p)
					return {
						coinMult = EconomyLogic.coinMult(perks, 0), -- the x6-capped multiplier
						incomeBoost = StatLogic.compute("incomeBoost", 1, perks),
						catchCoins = StatLogic.compute("catchCoins", 1, perks),
						ringRate = StatLogic.compute("ringRate", 1, perks),
						thawSpeed = StatLogic.compute("thawSpeed", 1, perks),
						width = Ice.widthFor(e.p),
						cap = Exhibit.capSeconds(e.p),
						reward = Rewards.coinsFor(prize :: any),
					}
				end
				-- nothing on show and nobody following: no talent, no skill, no huddle
				table.clear(profile.exhibit)
				table.clear(profile.followers)
				Exhibit.refresh(e.p)
				t.expect(Exhibit.slotCount(e.p) >= 4).toBe(true)
				-- G1 F-1 (closing fix 2026-12-10): every test pet is granted, and its grant has settled, before
				-- the baseline is measured. A grant finds species, and the Achievements check it queues
				-- (task.defer, so it runs at the test's first yield) can complete a found tier whose reward is
				-- an Income Rush (Config/Achievements FOUND_RUSH). Before this the grants came after the
				-- baseline and the first yield was the 1 s wait after ExhibitRemove: the rush landed there,
				-- `off.incomeBoost` was twice the baseline, and the test failed on the first run of every Play
				-- (2 of 2 fresh Plays in G1) and passed on a re-run (the tier and the rush stayed).
				local income = grant(Server, e.p, speciesFor(Server, "income"))
				local coins = grant(Server, e.p, speciesFor(Server, "coins"))
				local catch = grant(Server, e.p, speciesFor(Server, "catch"))
				local col = grant(Server, e.p, speciesFor(Server, "collector"))
				local bear = grant(Server, e.p, speciesFor(Server, "thaw"))
				t.expect(next(profile.exhibit)).toBe(nil) -- granted to storage: nothing on show yet
				task.wait(0.2) -- the grant hooks, the deferred Achievements and Album checks, Bonuses.schedule
				Bonuses.recompute(e.p)
				local before = measure()
				-- the baseline holds with the pets stored: after the 1 Hz Bonuses pass nothing has moved
				task.wait(Bonuses.TICK + 0.1)
				local still = measure()
				for key, value in before do
					t.expect(`baseline {key} {near(still[key], value)}`).toBe(`baseline {key} true`)
				end
				t.expect(next(profile.exhibit) == nil and next(profile.followers) == nil).toBe(true) -- still stored
				-- each talent's own value (a fraction; Collector: minutes)
				local vIncome, vCoins, vCatch =
					BonusLogic.talentOf(income), BonusLogic.talentOf(coins), BonusLogic.talentOf(catch)
				t.expect(vIncome > 0 and vCoins > 0 and vCatch > 0).toBe(true)
				profile.exhibit["1"] = income.id
				profile.exhibit["2"] = coins.id
				profile.exhibit["3"] = catch.id
				profile.exhibit["4"] = col.id
				Exhibit.refresh(e.p)
				Bonuses.recompute(e.p)
				local on = measure()
				-- Catch speed scales the R19 net (ring fill) rate
				t.expect(near(on.ringRate, before.ringRate * (1 + vCatch))).toBe(true)
				-- Income and Catch Coins act after the x6 coin multiplier cap: the capped multiplier is
				-- unchanged and the talent multiplies what it gives
				t.expect(near(on.coinMult, before.coinMult)).toBe(true)
				t.expect(near(on.incomeBoost, before.incomeBoost * (1 + vIncome))).toBe(true)
				-- the exhibit's multiplier is the capped coin multiplier with the album bonus
				-- (Exhibit.incomeMult), then the Income talent; the catch reward's has no album bonus
				local capped = EconomyLogic.coinMult(Perks.get(e.p), Album.bonus(e.p))
				t.expect(near(Exhibit.incomeMult(e.p), capped * on.incomeBoost)).toBe(true)
				t.expect(near(on.catchCoins, before.catchCoins * (1 + vCoins))).toBe(true)
				local sp = PetsConfig.byId.puddlehop
				local raw = EconomyLogic.thawCoins({ sp = "puddlehop", sz = 1, va = "normal", stars = 1 }, sp)
				t.expect(on.reward).toBe(math.floor(raw * on.coinMult * on.catchCoins))
				-- Collector raises the R8 cap, at most 120 min
				local minutes = BonusLogic.talentOf(col)
				t.expect(minutes > 0).toBe(true)
				t.expect(near(on.cap, before.cap + minutes * 60)).toBe(true)
				t.expect(on.cap <= 120 * 60 + 1e-6).toBe(true)
				-- the client draws the multiplier the server uses (after its 1 Hz publish; spec rev 150: with
				-- active play's factor, 1 unless a catch ran in the last window)
				Exhibit.accrue(e.p, 0.01)
				local shown = Exhibit.incomeMult(e.p) * Exhibit.activeFactor(e.p)
				t.expect(e.p:GetAttribute("IncomeMult")).toBe(math.floor(shown * 1000 + 0.5) / 1000)
				-- no remote accepts a bonus value: ExhibitAction(action, petId?, slot?) refuses a fourth
				-- argument (Guard "args") and nothing changes
				RateLimit.clear(e.p)
				Guard.dispatch("ExhibitAction", e.p, "remove", nil, 1, 0.5)
				t.expect(profile.exhibit["1"]).toBe(income.id)
				-- ExhibitRemove (action "remove", no pet id, the slot): every value drops back within 1 s
				for slot = 1, 4 do
					Guard.dispatch("ExhibitAction", e.p, "remove", nil, slot)
				end
				t.expect(next(profile.exhibit)).toBe(nil)
				task.wait(1.1)
				local off = measure()
				for key, value in before do
					t.expect(`{key} {near(off[key], value)}`).toBe(`{key} true`)
				end

				-- Thaw speed: R14 line width x 1 / (1 + bonus) (rev 69); never heat (R18)
				profile.exhibit["1"] = bear.id
				Exhibit.refresh(e.p)
				Bonuses.recompute(e.p)
				local thaw = measure()
				local vThaw = BonusLogic.talentOf(bear)
				t.expect(vThaw > 0).toBe(true)
				t.expect(near(thaw.width, before.width / (1 + vThaw))).toBe(true)
				t.expect(near(thaw.thawSpeed, before.thawSpeed)).toBe(true) -- R18 heat untouched
				local heat = IceLogic.heaterHeat(profile.heater)
				t.expect(EconomyLogic.meltSpeed(heat + 1, heat, Ice.speedFor(e.p))).toBe(0) -- still refused
				RateLimit.clear(e.p)
				Guard.dispatch("ExhibitAction", e.p, "remove", nil, 1)
				task.wait(1.1)
				t.expect(near(Ice.widthFor(e.p), before.width)).toBe(true)
			end)
		end
	)

	t.test("TAL-01-AC4 engine: Show best protects followers and talents and improves steady income", function()
		withProfile(t, function(e, profile, Bonuses)
			local Exhibit = require(e.server.Systems.Exhibit) :: any
			local Guard = require(e.server.Net.Guard) :: any
			table.clear(profile.pets)
			table.clear(profile.followers)
			table.clear(profile.exhibit)
			local function add(sp: string, stars: number): string
				local r = grant(e.server, e.p, sp, stars)
				r.sk = 5
				return r.id
			end
			local first, second = add("moon_owl", 5), add("antler_moose", 1)
			local thaw, catch, upgrade = add("elderbark_bear", 1), add("sunpatch_lynx", 1), add("sunpatch_lynx", 2)
			local weakest, income = add("inky_octopus", 4), add("amberheart_wyrm", 1)
			local slots = Exhibit.slotCount(e.p)
			local earners = {}
			for _ = 4, slots do
				table.insert(earners, add("moon_owl", 5))
			end
			task.wait(0.2)
			profile.followers = { first, second }
			local before = { ["1"] = thaw, ["2"] = catch, ["3"] = weakest }
			for k, uid in before do
				profile.exhibit[k] = uid
			end
			Bonuses.recompute(e.p)
			Guard.dispatch("ExhibitAction", e.p, "auto")
			t.expect(#profile.followers == 2 and profile.followers[1] == first and profile.followers[2] == second)
				.toBe(true)
			t.expect(profile.exhibit["1"]).toBe(thaw)
			t.expect(profile.exhibit["2"]).toBe(upgrade)
			local shown: { [string]: boolean } = {}
			for slot, uid in profile.exhibit do
				shown[uid] = true
				before[slot] = if uid == income then weakest else uid
			end
			for _, uid in earners do
				t.expect(shown[uid]).toBe(true)
			end
			t.expect(shown[income] and not (shown[first] or shown[second] or shown[weakest] or shown[catch])).toBe(true)
			t.expect(
				BonusLogic.steadyIncome(profile.exhibit, profile.pets, slots, 0)
					> BonusLogic.steadyIncome(before, profile.pets, slots, 0)
			).toBe(true)
		end)
	end)

	t.test("SKL-01-AC2 engine: Sure-foot applies within 1 s of following and ends within 1 s of Store", function()
		withProfile(t, function(e, profile, Bonuses)
			local Server = e.server
			local Guard = require(Server.Net.Guard) :: any
			local Movement = require(Server.Systems.Movement) :: any
			local RateLimit = require(Server.Net.RateLimit) :: any
			table.clear(profile.followers)
			local stag = grant(Server, e.p, "silverbirch_stag", 3)
			local base = Movement.walkSpeed(e.p)
			Guard.dispatch("PetFollow", e.p, stag.id, true)
			task.wait(1.1)
			t.expect(math.abs(Movement.walkSpeed(e.p) - base * 1.03) < 1e-6).toBe(true)
			local h = e.p.Character and e.p.Character:FindFirstChildOfClass("Humanoid")
			if h then
				t.expect(math.abs(h.WalkSpeed - base * 1.03) < 1e-3).toBe(true)
			end
			t.expect(Bonuses.slickAccel(e.p)).toBe(40)
			RateLimit.clear(e.p)
			Guard.dispatch("PetFollow", e.p, stag.id, false)
			task.wait(1.1)
			t.expect(math.abs(Movement.walkSpeed(e.p) - base) < 1e-6).toBe(true)
			t.expect(Bonuses.slickAccel(e.p)).toBe(nil)
		end)
	end)

	t.test("SKL-01-AC2 two owners: only the follower changes walk, movement budget and slick control", function()
		local e = env(t)
		local server = e.server
		local data = require(server.Data.PlayerData) :: any
		local list = QaTarget.participants()
		if #list < 2 or #game:GetService("Players"):GetPlayers() ~= #list or not data.USE_MOCK then
			t.skip("needs named players in isolated mock Play")
		end
		local a, b = list[1], list[2]
		local Guard = require(server.Net.Guard) :: any
		local RateLimit = require(server.Net.RateLimit) :: any
		local Movement = require(server.Systems.Movement) :: any
		local Bonuses = require(server.Systems.Bonuses) :: any
		local MoveLogic = require(Shared.Logic.MoveLogic)
		local QaRewards = require(script.Parent.QaRewards)
		local saved: { [Player]: any } = {}
		for _, p in { a, b } do
			local profile = data.get(p)
			local h = p.Character and p.Character:FindFirstChildOfClass("Humanoid")
			if
				not profile
				or not h
				or h.Health <= 0
				or Movement.isStunned(p)
				or Bonuses.withheldForQA(p)
				or Bonuses.state(p).skills.magnet
			then
				t.skip("needs two idle profiles with active characters")
			end
			saved[p] = { profile = profile, hum = h, budget = Movement.budget(p) }
		end
		local ok, err = pcall(function()
			for _, p in { a, b } do
				local st = saved[p]
				st.restore = QaRewards.begin(p)
				RateLimit.clear(p)
				table.clear(st.profile.followers)
				table.clear(st.profile.exhibit)
				st.uid = grant(server, p, "silverbirch_stag", 3).id
				Bonuses.recompute(p)
				st.base = Movement.walkSpeed(p)
			end
			local function transition(on: boolean, place: boolean)
				local start = os.clock()
				if place then
					Guard.dispatch("ExhibitAction", a, "place", saved[a].uid, 1)
				else
					Guard.dispatch("PetFollow", a, saved[a].uid, on)
				end
				local expected = saved[a].base * (if on then 1.03 else 1)
				repeat
					task.wait()
				until math.abs(saved[a].hum.WalkSpeed - expected) < 1e-3 or os.clock() - start >= 1
				t.expect(os.clock() - start <= 1).toBe(true)
				t.expect(math.abs(Movement.walkSpeed(a) - expected) < 1e-6).toBe(true)
				t.expect(math.abs(saved[a].hum.WalkSpeed - expected) < 1e-3).toBe(true)
				local slick = require(Shared.Logic.SlickLogic)
				local dt = 1 / 60
				local function acceleration(p: Player)
					local walk = Movement.walkSpeed(p)
					local vel = slick.drift(Vector3.zero, Vector3.zAxis * walk, walk, dt, Bonuses.slickAccel(p))
					return vel.Magnitude / dt
				end
				t.expect(math.abs(acceleration(a) - (if on then 40 else 20)) < 1e-3).toBe(true)
				t.expect(math.abs(acceleration(b) - 20) < 1e-3).toBe(true)
				t.expect(Bonuses.slickAccel(a)).toBe(if on then 40 else nil)
				t.expect(saved[b].profile.exhibit["1"]).toBe(saved[b].uid)
				t.expect(math.abs(saved[b].hum.WalkSpeed - saved[b].base) < 1e-3).toBe(true)
				t.expect(Bonuses.slickAccel(b)).toBe(nil)
				Movement.reset(a)
				t.expect(math.abs(Movement.budget(a) - MoveLogic.cap(expected)) < 1e-5).toBe(true)
			end
			Guard.dispatch("ExhibitAction", b, "place", saved[b].uid, 1)
			transition(true, false)
			-- Even a forged Humanoid speed cannot supply a larger server allowance.
			saved[a].hum.WalkSpeed = 500
			Movement.reset(a)
			local budget = Movement.budget(a)
			Movement.apply(a)
			t.expect(math.abs(budget - MoveLogic.cap(saved[a].base * 1.03)) < 1e-5).toBe(true)
			local walk = Movement.walkSpeed(a)
			local excess = budget + walk * MoveLogic.SLACK * 0.1 + 1
			t.expect(MoveLogic.ok(MoveLogic.spend(budget, walk, 0.1, excess))).toBe(false)
			transition(false, false)
			transition(true, false)
			transition(false, true)
			t.expect(saved[a].profile.exhibit["1"]).toBe(saved[a].uid)
			t.expect(next(saved[a].profile.followers)).toBe(nil)
		end)
		for _, p in { a, b } do
			if saved[p].restore then
				saved[p].restore()
				Movement.apply(p)
				Movement.reset(p, saved[p].budget, true)
				RateLimit.clear(p)
			end
		end
		if not ok then
			error(err, 0)
		end
	end)

	t.test("SKL-01-AC3/AC8 engine: skill ties, net boundary and Steady grace survive a Store", function()
		withProfile(t, function(e, profile, Bonuses)
			local Server = e.server
			local Guard = require(Server.Net.Guard) :: any
			local Perks = require(Server.Systems.Perks) :: any
			local CatchLogic = require(Shared.Logic.CatchLogic) :: any
			table.clear(profile.exhibit)
			table.clear(profile.followers)
			profile.followSlots = 4
			local stag = grant(Server, e.p, "silverbirch_stag", 3)
			local hare = grant(Server, e.p, "snow_hare")
			local manta = grant(Server, e.p, "manta_glider")
			local tortoise = grant(Server, e.p, "kiln_tortoise")
			Bonuses.recompute(e.p)
			local base = Bonuses.netRadius(e.p)
			profile.followers = { stag.id, hare.id, manta.id, tortoise.id }
			Bonuses.recompute(e.p)
			local state = Bonuses.state(e.p)
			t.expect(state.skills.sureFoot.uid).toBe(stag.id)
			t.expect(state.lines[hare.id].st).toBe("off")
			local radius = Bonuses.netRadius(e.p)
			t.expect(math.abs(radius - base * 1.05) < 1e-6).toBe(true)
			t.expect(math.abs(radius - (e.p:GetAttribute("NetRadius") :: number)) <= 0.00501).toBe(true)
			local edge = Vector3.xAxis * ((radius + base) / 2)
			t.expect(CatchLogic.inRange(edge, Vector3.zero, radius)).toBe(true)
			t.expect(CatchLogic.inRange(edge, Vector3.zero, base)).toBe(false)
			Guard.dispatch("PetFollow", e.p, stag.id, false)
			local untilAt = os.clock() + 1
			repeat
				task.wait()
				state = Bonuses.state(e.p)
			until state.skills.sureFoot.uid == hare.id or os.clock() >= untilAt
			t.expect(state.skills.sureFoot.uid).toBe(hare.id)
			t.expect(state.lines[hare.id].st).toBe("on")
			t.expect(Bonuses.netRadius(e.p)).toBe(radius)
			local flags = Perks.get(e.p)
			local drain = StatLogic.compute("ringDrain", CatchLogic.DRAIN, flags)
			local grace = StatLogic.compute("ringGrace", CatchLogic.DRAIN_DELAY, flags)
			t.expect(CatchLogic.stepRing(0.5, false, 1.25, 0.25, 1, false, drain, grace)).toBe(0.5)
			local ring = CatchLogic.stepRing(0.5, false, 1.5, 0.25, 1, false, drain, grace)
			t.expect(math.abs(ring - (0.5 - 0.085 * 0.25)) < 1e-6).toBe(true)
		end)
	end)

	t.test("SKL-01-AC3 engine: an active chase gains and loses Wide net and Steady on the same runner", function()
		withProfile(t, function(e, profile, Bonuses)
			if not (require(e.server.Data.PlayerData) :: any).USE_MOCK then
				t.skip("live ring boundary requires isolated mock Play")
			end
			local Movement = require(e.server.Systems.Movement) :: any
			local char = e.p.Character :: Model
			local root = char:FindFirstChild("HumanoidRootPart") :: BasePart
			local pivot, budget, anchored = char:GetPivot(), Movement.budget(e.p), root.Anchored
			local Catch = require(e.server.Systems.Catch) :: any
			local Rewards = require(e.server.Systems.Rewards) :: any
			local IceLogic = require(Shared.Logic.IceLogic) :: any
			local CatchLogic = require(Shared.Logic.CatchLogic) :: any
			local zone = (require(Shared.Config.Biomes) :: any).starter
			assert(not Catch.active(e.p) and #Catch.parkedOf(e.p) == 0, "requires an idle test player")
			table.clear(profile.exhibit)
			table.clear(profile.followers)
			profile.followSlots = 2
			local wide = grant(e.server, e.p, "manta_glider")
			local steady = grant(e.server, e.p, "kiln_tortoise")
			local talent = grant(e.server, e.p, speciesFor(e.server, "catch"))
			local mult = 1 + BonusLogic.talentOf(talent)
			assert(mult > 1, "fixture needs a ring fill talent")
			Bonuses.recompute(e.p)
			local base = Bonuses.netRadius(e.p)
			local prize = Rewards.create(e.p, IceLogic.fixed("moss_bun"), "qa")
			prize.at, prize.biome, prize.cls = zone.origin, zone.id, prize.roll.cls
			local ok, err = pcall(function()
				assert(Rewards.release(prize, "catch"))
				local run = Catch.runFor(e.p)
				local baseRate = run.rate
				assert(baseRate > 0, "catch must start with a positive fill rate")
				-- Slow only this QA runner so its movement cannot cross the narrow
				-- test band between network ticks. Keep live ground, rewind and R21.
				run.ring = 0.35
				run.world.maxSpeed = 0.025
				run.r.cooldown = 20
				root.Anchored = true
				local function standAt(ratio: number)
					root.CFrame = CFrame.new(run.r.pos + Vector3.new(base * ratio, 3, 0))
					Movement.reset(e.p, budget, true)
				end
				local function waitFor(check: () -> boolean, message: string)
					local deadline = os.clock() + 3
					repeat
						task.wait()
						assert(Catch.runFor(e.p) == run and run.errors == 0, "runner stopped")
						if check() then
							return
						end
					until os.clock() >= deadline
					error(message)
				end
				local function expectRing(radius: number, drain: number, grace: number, rate: number)
					local deadline = os.clock() + 1
					repeat
						assert(Catch.runFor(e.p) == run and run.errors == 0, "runner lost or restarted")
						assert(run.ring > 0, "changing bonuses lost existing progress")
						if
							math.abs(run.part:GetAttribute("NetRadius") - radius) < 1e-5
							and math.abs(run.world.reach - radius) < 1e-5
							and math.abs(run.drain - drain) < 1e-5
							and math.abs(run.grace - grace) < 1e-5
							and math.abs(run.rate - rate) < 1e-5
						then
							return
						end
						task.wait()
					until os.clock() >= deadline
					error(
						`chase did not update: expected radius {radius}, drain {drain}, grace {grace}, rate {rate}, got {run.rate}`
					)
				end
				expectRing(base, CatchLogic.DRAIN, CatchLogic.DRAIN_DELAY, baseRate)
				-- The talent multiplies the fill rate before CatchLogic.fillRate's soft-contact taper
				-- (rev f72027ca moved the knee to 3 s, so this 3 s starter hold sits on it): work the
				-- boosted rate out through the same formula the server uses, from this run's inputs.
				local Effects = require(e.server.Data.CompanionEffects) :: any
				local function rateWith(m: number): number
					return CatchLogic.fillRate(
						prize.roll.rarity,
						run.archetype,
						zone.rules.gear,
						profile.boots,
						profile.net,
						zone.index,
						m * Effects.get().fill
					)
				end
				t.expect(math.abs(rateWith(1) - baseRate) < 1e-9).toBe(true)
				local boosted = rateWith(mult)
				t.expect(boosted > baseRate).toBe(true)
				profile.followers = { wide.id, steady.id }
				profile.exhibit["1"] = talent.id
				Bonuses.recompute(e.p)
				expectRing(base * 1.05, 0.085, 1.5, boosted)
				-- The server must fill in the extra 5% band, then honour the whole grace.
				standAt(1.025)
				local start = run.ring
				waitFor(function()
					return run.part:GetAttribute("InRange") == true and run.ring > start
				end, "no server fill inside the Wide net band")
				standAt(1.2)
				waitFor(function()
					return run.part:GetAttribute("InRange") == false and run.outFor > 0
				end, "server still filling outside the enlarged radius")
				local before = run.ring
				waitFor(function()
					return run.outFor >= 1.2
				end, "no elapsed time outside the net")
				t.expect(run.ring).toBe(before)
				waitFor(function()
					return run.outFor > 1.7
				end, "Steady drain never started")
				t.expect(math.abs(run.ring - (before - (run.outFor - 1.5) * 0.085)) < 1e-5).toBe(true)
				table.clear(profile.followers)
				table.clear(profile.exhibit)
				Bonuses.recompute(e.p)
				expectRing(base, CatchLogic.DRAIN, CatchLogic.DRAIN_DELAY, baseRate)
				standAt(1.025)
				local after = run.ring
				waitFor(function()
					return run.ring < after
				end, "server kept the Wide net band after Store")
				t.expect(run.part:GetAttribute("InRange")).toBe(false)
			end)
			char:PivotTo(pivot)
			root.Anchored = anchored
			Movement.reset(e.p, budget, true)
			if Catch.runFor(e.p) and Catch.runFor(e.p).prize == prize then
				Catch.stop(e.p, "skill fixture")
			else
				Rewards.discard(prize, "skill fixture")
			end
			if not ok then
				error(err, 0)
			end
		end)
	end)

	t.test("SKL-01-AC4/AC8 engine: only the stronger Hearth narrows a trace and neither raises Heat", function()
		withProfile(t, function(e, profile, Bonuses)
			local Server = e.server
			local Heat = require(Server.Systems.Heat) :: any
			local Perks = require(Server.Systems.Perks) :: any
			local function sample(): number
				Bonuses.recompute(e.p)
				Bonuses.tick()
				Bonuses.recompute(e.p)
				return EconomyLogic.lineWidth(0, Perks.get(e.p))
			end
			table.clear(profile.exhibit)
			table.clear(profile.followers)
			profile.followSlots = 4
			local fox = grant(Server, e.p, "flare_fennec")
			local phoenix = grant(Server, e.p, "solar_phoenix", 5)
			local width = sample()
			local heat = Heat.of(e.p)
			profile.followers = { fox.id, phoenix.id }
			t.expect(math.abs(sample() - width / 1.12) < 1e-6).toBe(true)
			t.expect(e.p:GetAttribute("Hearth")).toBe(4)
			t.expect(Heat.of(e.p)).toBe(heat)
			profile.followers = { fox.id }
			t.expect(math.abs(sample() - width / 1.03) < 1e-6).toBe(true)
			t.expect(Heat.of(e.p)).toBe(heat)
			table.clear(profile.followers)
			t.expect(sample()).toBe(width)
			t.expect(e.p:GetAttribute("Hearth")).toBe(nil)
		end)
	end)

	t.test("SKL-01-AC4 engine: two Hearth owners share only the strongest reduction within 20 studs", function()
		local Server = env(t).server
		local list: { Player } = QaTarget.participants()
		local PlayerData = require(Server.Data.PlayerData) :: any
		-- tick() visits the whole server, including Magnet. Never run this among bystanders.
		if #list ~= 3 or #game:GetService("Players"):GetPlayers() ~= 3 or not PlayerData.USE_MOCK then
			t.skip("needs isolated mock Play: runTests(A, PetMetaEngine.spec, B, C)")
		end
		local Movement = require(Server.Systems.Movement) :: any
		local Bonuses = require(Server.Systems.Bonuses) :: any
		local Ice = require(Server.Systems.Ice) :: any
		local Heat = require(Server.Systems.Heat) :: any
		local Economy = require(Shared.Config.Economy) :: any
		local Trace = require(Shared.Config.Trace) :: any
		local probe: any = nil
		local IceLogic = require(Shared.Logic.IceLogic)
		local FocusFrame = require(Shared.Logic.FocusFrame)
		local saved: { [Player]: any } = {}
		for _, p in list do
			local profile = PlayerData.get(p)
			local char = p.Character
			if
				not profile
				or not char
				or not char:FindFirstChild("HumanoidRootPart")
				or Ice.attemptOf(p)
				or Bonuses.state(p).skills.magnet
				or Bonuses.withheldForQA(p)
			then
				t.skip("needs three ready testers without Magnet or another bonus fixture")
			end
			saved[p] = {
				char = char,
				pivot = (char :: Model):GetPivot(),
				budget = Movement.budget(p),
				profile = profile,
				pets = profile.pets,
				followers = profile.followers,
				slots = profile.followSlots,
				huddles = profile.huddles,
				exhibit = profile.exhibit,
			}
		end
		local A, B, C = list[1], list[2], list[3]
		local initialHeater = saved[C].profile.heater
		local function place(p: Player, dx: number)
			saved[p].char:PivotTo(saved[A].pivot * CFrame.new(dx, 0, 0))
			Movement.reset(p, saved[p].budget, true)
		end
		local function sample()
			for _, p in list do
				Bonuses.recompute(p)
			end
			Bonuses.tick()
			for _, p in list do
				Bonuses.recompute(p)
			end
		end
		local ok, err = pcall(function()
			-- Swap references without yielding. A real grant would schedule album and
			-- achievement payouts after cleanup. Only the bonus reader needs these records.
			for _, p in list do
				PlayerData.markQA(p)
				Bonuses.quietForQA(p, true)
				local profile = saved[p].profile
				profile.huddles = PlayerData.deepCopy(profile.huddles)
				profile.pets, profile.exhibit, profile.followers, profile.followSlots = {}, {}, {}, 1
			end
			-- A late-game heater can shatter the probe and grant real QA rewards on contact.
			saved[C].profile.heater = 1
			place(A, 0)
			place(B, -4)
			place(C, 15)
			sample()
			for _, p in list do
				saved[p].heat = Heat.of(p)
				saved[p].width = Ice.widthFor(p)
			end
			local function owner(p: Player, species: string)
				local profile = saved[p].profile
				profile.pets[species] = { id = species, sp = species, stars = 1 }
				profile.followers = { species }
			end
			local function check(p: Player, factor: number)
				-- R14 rev 69: the server applies Hearth to dwell through line width.
				local width = math.max(Trace.WIDTH_FLOOR, saved[p].width / factor)
				t.expect(math.abs(Ice.widthFor(p) - width) < 1e-6).toBe(true)
				local applied = 1
				for _, mod in Bonuses.modifiers(p) or {} do
					if mod.id == "pet.hearth" then
						applied *= mod.mult
					end
				end
				t.expect(math.abs(applied - 1 / factor) < 1e-6).toBe(true)
				t.expect(Heat.of(p)).toBe(saved[p].heat)
				t.expect(Ice.speedFor(p) <= Economy.SPEED_CAP).toBe(true)
			end
			-- Keep C at one fixed spot and change only the owners' positions.
			-- Compare the server's accepted beam on the same block, independent
			-- of the random layout, weather and the minimum seconds per seam.
			local root = saved[C].char:FindFirstChild("HumanoidRootPart") :: BasePart
			local roll = IceLogic.rollClass("birch", "small", Random.new(106), 0)
			probe = Ice.spawnBlock("birch", "qa", roll, root.CFrame * CFrame.new(0, -3, -7), "qa#hearth", C)
			local function acceptedWidth()
				local part = probe.part
				part.CFrame = root.CFrame * CFrame.new(0, -3 + part.Size.Y / 2, -7)
				local face = FocusFrame.pickFace(part.CFrame, part.Size, root.Position)
				local began, why = Ice.handlers.begin(C, probe.id, face, nil, 2)
				assert(began, why)
				local m = probe.melt
				assert(require(Shared.Logic.TraceLogic).band(m) == "fair", "Hearth probe must be fair")
				local width = probe.thaw.width
				local okReport, reason = Ice.handlers.update(
					C,
					probe.id,
					probe.seq + 1,
					m.layer,
					m.contact,
					{ 0, 0, Trace.START },
					nil,
					2,
					0
				)
				assert(okReport, reason)
				Ice.releaseFor(C)
				return width
			end
			local width0 = acceptedWidth()
			owner(A, "flare_fennec")
			sample()
			check(C, 1.03)
			owner(B, "solar_phoenix")
			sample()
			t.expect(A:GetAttribute("Hearth")).toBe(1)
			t.expect(B:GetAttribute("Hearth")).toBe(4)
			check(A, 1.12)
			check(B, 1.12)
			check(C, 1.12) -- 15 from A, 19 from B
			local expected = math.max(Trace.WIDTH_FLOOR, saved[C].width / 1.12)
			t.expect(math.abs(acceptedWidth() / width0 - expected / saved[C].width) < 1e-6).toBe(true)
			place(C, 17)
			sample()
			check(C, 1.03)
			place(C, 15)
			place(A, -10)
			place(B, -14)
			sample()
			check(C, 1)
			t.expect(math.abs(acceptedWidth() / width0 - 1) < 1e-6).toBe(true)
		end)
		saved[C].profile.heater = initialHeater
		if probe and Ice.get(probe.id) then
			Ice.releaseFor(C)
			Ice.remove(probe)
		end
		-- Restore every profile before refreshing any cross-player state. Deferred
		-- recomputes scheduled by tick will see only the original followers.
		for _, s in saved do
			local profile = s.profile
			profile.pets, profile.exhibit, profile.followers, profile.followSlots =
				s.pets, s.exhibit, s.followers, s.slots
		end
		for p, s in saved do
			s.char:PivotTo(s.pivot)
			Movement.reset(p, s.budget, true)
		end
		local restored, why = pcall(function()
			sample()
			return nil
		end)
		for p, s in saved do
			s.profile.huddles = s.huddles
			Bonuses.quietForQA(p, false)
		end
		if not ok then
			error(err, 0)
		end
		if not restored then
			error(why, 0)
		end
	end)

	t.test("SKL-01-AC5 engine: Keen nose reacts to reservations and Store and ignores Spark", function()
		local e = env(t)
		local server = e.server
		local data = require(server.Data.PlayerData) :: any
		local list = QaTarget.participants()
		if #list < 2 or #game:GetService("Players"):GetPlayers() ~= #list or not data.USE_MOCK then
			t.skip("needs named players in isolated mock Play")
		end
		local Bonuses = require(server.Systems.Bonuses) :: any
		for _, p in list do
			local skill = Bonuses.state(p).skills
			if not data.get(p) or not p.Character or skill.keenNose or skill.magnet or Bonuses.withheldForQA(p) then
				t.skip("needs idle profiles without Keen nose or Magnet")
			end
		end
		local Movement = require(server.Systems.Movement) :: any
		local Heat = require(server.Systems.Heat) :: any
		local Ice = require(server.Systems.Ice) :: any
		local IceLogic = require(Shared.Logic.IceLogic)
		local Biomes = require(Shared.Config.Biomes)
		local Rarities = require(Shared.Config.Rarities)
		local a, b = list[1], list[2]
		local profile = data.get(a)
		local char = a.Character :: Model
		local pivot, budget = char:GetPivot(), Movement.budget(a)
		local restore = require(script.Parent.QaRewards).begin(a)
		local blocks = {}
		local ok, err = pcall(function()
			-- No yield with the synthetic tags or displaced character. Use real tagged
			-- blocks and exercise the same server tick which targets the owner's client.
			char:PivotTo(CFrame.new(Biomes.starter.origin + Vector3.new(0, 3, 0)))
			Movement.reset(a, budget, true)
			local origin = Movement.lastValid(a)
			t.expect(Movement.areaAt(origin)).toBe("birch")
			local wolf = grant(server, a, "howl_wolf")
			profile.followers = { wolf.id }
			Bonuses.recompute(a)
			local function fixture(rarity: string, x: number): any
				local roll = IceLogic.rollClass("birch", "small", Random.new(106), 0)
				local block = Ice.spawnBlock("birch", "qa", roll, CFrame.new(origin), `qa#sense{#blocks + 1}`, nil)
				table.insert(blocks, block)
				block.part.CFrame = CFrame.new(origin + Vector3.new(x, 0, 0))
				block.part:SetAttribute("Rarity", rarity)
				block.part:SetAttribute("Heat", 1)
				return block
			end
			-- Use the two closest Divine candidates so random natural blocks cannot
			-- make this check depend on a particular zone's rolled roster.
			for _, rarity in Rarities.list do
				fixture(rarity.id, 8 + rarity.tier)
			end
			local near, far = fixture("divine", 1), fixture("divine", 2)
			fixture("legendary", 0.1).part:SetAttribute("ReservedBy", b.UserId)
			fixture("divine", 0.2).part:SetAttribute("ReservedBy", b.UserId)
			fixture("divine", 0.3).part:SetAttribute("OwnerId", b.UserId)
			fixture("divine", 0.4).part:SetAttribute("Heat", Heat.of(a) + 1)
			local function check(id: string)
				Bonuses.tick()
				t.expect(Bonuses.senseFor(a)).toBe(id)
				t.expect(Bonuses.senseFor(b)).toBe("")
			end
			near.part:SetAttribute("Spark", "D")
			far.part:SetAttribute("Spark", "S+")
			check(near.id)
			near.part:SetAttribute("Spark", "S+")
			far.part:SetAttribute("Spark", "D")
			check(near.id)
			near.part:SetAttribute("ReservedBy", b.UserId)
			check(far.id)
			table.clear(profile.followers)
			Bonuses.recompute(a)
			check("")
		end)
		for _, block in blocks do
			Ice.remove(block)
		end
		char:PivotTo(pivot)
		Movement.reset(a, budget, true)
		restore()
		Bonuses.tick()
		if not ok then
			error(err, 0)
		end
	end)

	t.test("SKL-01-AC6 engine: Magnet pays the collector once through Wallet and resets it", function()
		withProfile(t, function(e, profile, Bonuses)
			local Server = e.server
			table.clear(profile.followers)
			local mag = grant(Server, e.p, "longsnout")
			table.insert(profile.followers, mag.id)
			Bonuses.recompute(e.p)
			t.expect(Bonuses.state(e.p).skills.magnet ~= nil).toBe(true)
			profile.collector.stored = 500
			local coins = profile.coins
			Bonuses.tick() -- starts the interval
			local Analytics = require(Server.Analytics) :: any
			local events = {}
			-- The backend is shared. Capture just the synchronous grant, with
			-- no yield and unconditional restoration before checking assertions.
			Analytics.setBackend({
				economy = function(player: Player, flow, currency, amount, balance, kind, sku)
					if player == e.p then
						table.insert(events, {
							flow = flow,
							currency = currency,
							amount = amount,
							balance = balance,
							kind = kind,
							sku = sku,
						})
					end
				end,
				custom = function() end,
				onboarding = function() end,
			})
			local ok, err = pcall(function()
				Bonuses.magnetDueForQA(e.p)
				Bonuses.tick()
				t.expect(profile.coins - coins).toBe(500)
				t.expect(profile.collector.stored).toBe(0)
				profile.collector.stored = 80
				Bonuses.tick()
				t.expect(profile.collector.stored).toBe(80)
				profile.collector.stored = 0
				Bonuses.magnetDueForQA(e.p)
				Bonuses.tick()
				t.expect(profile.coins - coins).toBe(500)
			end)
			Analytics.setBackend(nil)
			if not ok then
				error(err, 0)
			end
			t.expect(#events).toBe(1)
			t.expect(events[1].flow).toBe("source")
			t.expect(events[1].kind).toBe("Income")
			t.expect(events[1].sku).toBe("magnet")
			t.expect(events[1].amount).toBe(500)
			t.expect(events[1].balance).toBe(coins + 500)
		end)
	end)

	-- Spec rev 129: Tide Pool is a base huddle (Put on base, HuddleBase); Pond Pals a follow one
	-- (Follow them, HuddleFollow). Each remote refuses the other place with "place".
	t.test("HDL-01-AC2/AC4/AC6 engine: reveal at half, complete, HuddleBase, HuddleFollow and refusals", function()
		local HttpService: HttpService = nil :: any -- set in Play (offline the test skips first)
		local synced = ""
		local after: any = nil
		local me: Player = nil :: any
		local held = withProfile(t, function(e, profile, Bonuses)
			local Server = e.server
			local Guard = require(Server.Net.Guard) :: any
			local Pets = require(Server.Systems.Pets) :: any
			local RateLimit = require(Server.Net.RateLimit) :: any
			local QA = e.qa
			HttpService = game:GetService("HttpService")
			after = Bonuses
			me = e.p
			-- what the client was sent before the test (re-check 2026-12-05: it must not change)
			synced = HttpService:JSONEncode(Bonuses.clientViews(e.p))
			profile.huddles = {}
			for _, sp in
				{
					"pinch_crab",
					"tidestar",
					"shell_hermit",
					"glow_newt",
					"pale_cavefish",
					"frillgill_axolotl",
					"axolotl_king",
					"puddlehop",
					"lilynewt",
				}
			do
				profile.album[sp] = nil
			end
			local members =
				{ pinch_crab = true, tidestar = true, shell_hermit = true, puddlehop = true, lilynewt = true }
			for id, r in profile.pets do
				if members[r.sp] then
					profile.pets[id] = nil
				end
			end
			table.clear(profile.followers)
			table.clear(profile.exhibit)
			-- refusals in order; Follow them's are marked "F:" (Put on base's are bare)
			local rejects: { string } = {}
			local off = Guard.onReject(function(_p: Player, remote: string, reason: string, count: number)
				if remote == "HuddleFollow" or remote == "HuddleBase" then
					for _ = 1, count do
						table.insert(rejects, if remote == "HuddleFollow" then `F:{reason}` else reason)
					end
				end
			end)
			local ok, err = pcall(function()
				local a = grant(Server, e.p, "pinch_crab")
				Bonuses.recompute(e.p)
				t.expect(profile.huddles.tidePool).toBe(nil)
				t.expect(#Bonuses.views(e.p) == 0 or Bonuses.views(e.p)[1].id ~= "tidePool").toBe(true)
				grant(Server, e.p, "tidestar")
				Bonuses.recompute(e.p)
				t.expect(type(profile.huddles.tidePool.s)).toBe("number")
				t.expect(profile.huddles.tidePool.f).toBe(nil)
				-- Put on base before every member is owned: "members"
				RateLimit.clear(e.p)
				Guard.dispatch("HuddleBase", e.p, "tidePool")
				local c = grant(Server, e.p, "shell_hermit")
				Bonuses.recompute(e.p)
				t.expect(type(profile.huddles.tidePool.f)).toBe("number")
				-- test data stays off the client: the completion's card is held back and the synced
				-- views are the ones from before the test, while the live views name Tide Pool
				t.expect(table.find(Bonuses.withheldForQA(e.p) or {}, "tidePool") ~= nil).toBe(true)
				t.expect(HttpService:JSONEncode(Bonuses.clientViews(e.p))).toBe(synced)
				local live = false
				for _, v in Bonuses.views(e.p) do
					live = live or v.id == "tidePool"
				end
				t.expect(live).toBe(true)
				-- Follow them on a base synergy: "place", nothing moves
				RateLimit.clear(e.p)
				Guard.dispatch("HuddleFollow", e.p, "tidePool")
				t.expect(#profile.followers).toBe(0)
				-- Put on base: one copy of each member on an active exhibit slot (the base is empty)
				task.wait(1.1)
				Guard.dispatch("HuddleBase", e.p, "tidePool")
				local shown: { [string]: boolean } = {}
				for _, uid in profile.exhibit do
					local r = profile.pets[uid]
					if r then
						shown[r.sp] = true
					end
				end
				t.expect(shown.pinch_crab and shown.tidestar and shown.shell_hermit).toBe(true)
				t.expect(#profile.followers).toBe(0)
				Bonuses.recompute(e.p)
				local active = false
				for _, h in Bonuses.state(e.p).huddles do
					active = active or h.id == "tidePool"
				end
				t.expect(active).toBe(true)
				-- Follow them on a follow synergy still works (Pond Pals reveals and completes at once)
				grant(Server, e.p, "puddlehop")
				grant(Server, e.p, "lilynewt")
				Bonuses.recompute(e.p)
				t.expect((QA:Invoke("followSlots", e.p.UserId, 2) :: any).slots).toBe(2)
				task.wait(1.1)
				Guard.dispatch("HuddleFollow", e.p, "pondPals")
				t.expect(#profile.followers).toBe(2)
				-- hidden, unknown and malformed ids
				task.wait(1.1)
				Guard.dispatch("HuddleBase", e.p, "glowPool")
				task.wait(1.1)
				Guard.dispatch("HuddleBase", e.p, "notAHuddle")
				task.wait(1.1)
				Guard.dispatch("HuddleBase", e.p, string.rep("x", 41))
				-- a member's only copy offered in a trade
				table.clear(profile.exhibit)
				Pets.setTradeLocked(e.p, { a.id })
				task.wait(1.1)
				Guard.dispatch("HuddleBase", e.p, "tidePool")
				Pets.setTradeLocked(e.p, nil)
				-- 5 requests in a second: 2 reach the handler, the rest are rate drops
				RateLimit.clear(e.p)
				for _ = 1, 5 do
					Guard.dispatch("HuddleBase", e.p, "notAHuddle")
				end
				Guard.flushDrops(e.p)
				task.wait(0.1)
				t.expect(table.concat(rejects, ","))
					.toBe("members,F:place,hidden,hidden,args,trade,hidden,hidden,rate,rate,rate")
				table.clear(rejects)
				RateLimit.clear(e.p)
				for _ = 1, 5 do
					Guard.dispatch("HuddleFollow", e.p, "notAHuddle")
				end
				Guard.flushDrops(e.p)
				task.wait(0.1)
				t.expect(table.concat(rejects, ",")).toBe("F:hidden,F:hidden,F:rate,F:rate,F:rate")
				t.expect(c ~= nil).toBe(true)
			end)
			off()
			if not ok then
				error(err, 0)
			end
		end)
		-- the restored profile is loud again; what the client holds never changed, so its
		-- once-per-session check still lets the real Tide Pool card through
		t.expect(table.find(held, "tidePool") ~= nil).toBe(true)
		t.expect(after.withheldForQA(me)).toBe(nil)
		t.expect(HttpService:JSONEncode(after.clientViews(me))).toBe(synced)
	end)

	-- Spec rev 90 (R18, §3 Heat): Systems/Heat on the live server. The player's Heat counts research
	-- live, a Heat talent on show (not stored), a Heat huddle in its place (rev 129: Burrow Buddies on
	-- show), sends `heat` and
	-- `heatBonus` in the snapshot, and Ice.thawFor (the server's thaw) uses it: Birch Medium (need 15)
	-- melts nothing at 14 Heat and melts at 15.
	t.test(
		"rev 90 engine: Systems/Heat counts research, a Heat talent on show, a Heat huddle; snapshot and thaw use it",
		function()
			withProfile(t, function(e, profile, Bonuses)
				local Server = e.server
				local Exhibit = require(Server.Systems.Exhibit) :: any
				local Heat = require(Server.Systems.Heat) :: any
				local Sync = require(Server.Systems.Sync) :: any
				local Ice = require(Server.Systems.Ice) :: any
				local IceLogic = require(Shared.Logic.IceLogic) :: any
				local Biomes = require(Shared.Config.Biomes) :: any
				local function near(a: number, b: number): boolean
					return math.abs(a - b) <= 1e-9
				end
				local heater, level = profile.heater, profile.bestiaryLevel
				local stub: Part? = nil
				local ok, err = pcall(function()
					profile.heater = 1
					profile.bestiaryLevel = 0
					table.clear(profile.exhibit)
					table.clear(profile.followers)
					Exhibit.refresh(e.p)
					Bonuses.recompute(e.p)
					t.expect(Heat.bonus(e.p)).toBe(0)
					t.expect(Heat.of(e.p)).toBe(10)
					-- research counts at once (read live from the profile)
					profile.bestiaryLevel = 2
					t.expect(near(Heat.bonus(e.p), 0.1)).toBe(true)
					t.expect(Heat.of(e.p)).toBe(11)
					-- a stored Heat talent counts for nothing; on show it adds its value (Anvil Bull +15 %)
					local bull = grant(Server, e.p, "anvil_bull")
					Bonuses.recompute(e.p)
					t.expect(near(Heat.bonus(e.p), 0.1)).toBe(true)
					profile.exhibit["1"] = bull.id
					Exhibit.refresh(e.p)
					Bonuses.recompute(e.p)
					t.expect(near(Heat.bonus(e.p), 0.25)).toBe(true)
					t.expect(Heat.of(e.p)).toBe(12)
					-- a Heat huddle while its members are on show (Burrow Buddies +15 %, a base huddle since
					-- spec rev 129)
					local a = grant(Server, e.p, "moss_bun")
					local b = grant(Server, e.p, "acorn_squeak")
					profile.followers = { a.id, b.id }
					Bonuses.recompute(e.p)
					t.expect(near(Heat.bonus(e.p), 0.25)).toBe(true) -- following does not count for it
					table.clear(profile.followers)
					profile.exhibit["2"] = a.id
					profile.exhibit["3"] = b.id
					Exhibit.refresh(e.p)
					Bonuses.recompute(e.p)
					t.expect(near(Heat.bonus(e.p), 0.4)).toBe(true)
					t.expect(Heat.of(e.p)).toBe(14)
					local snap = Sync.snapshot(e.p)
					t.expect(snap.heat).toBe(14)
					t.expect(near(snap.heatBonus, 0.4)).toBe(true)
					-- the server's thaw of a Birch Medium block (needs 15): nothing melts at 14, it melts at 15.
					-- F-h (Studio batch 2026-12-09): its part is a real, unparented Part. A table with only `Size`
					-- broke when Ice.speedFor started reading the block's `Warm` attribute (Vents.flags, ZON-06);
					-- a Part has every member the thaw reads, now and later.
					local birch = Biomes.starter.id
					local part = Instance.new("Part")
					part.Size = Vector3.new(5, 5, 5)
					stub = part
					local block = {
						roll = { rarity = "common" },
						seed = 7,
						cls = "medium",
						biome = birch,
						heat = IceLogic.requiredHeat(birch, "medium"),
						thawFactor = 1,
						part = part,
					}
					t.expect(block.heat).toBe(15)
					t.expect(Ice.thawFor(e.p, block :: any, 1).melt).toBe(0)
					profile.bestiaryLevel = 3 -- +15 % research, +30 % pets: 10 x 1.45 = 14.5 -> 14
					t.expect(Heat.of(e.p)).toBe(14)
					profile.bestiaryLevel = 4 -- +50 %: 15
					t.expect(Heat.of(e.p)).toBe(15)
					t.expect(Ice.thawFor(e.p, block :: any, 1).melt > 0).toBe(true)
				end)
				profile.heater = heater
				profile.bestiaryLevel = level
				if stub then
					stub:Destroy()
				end
				if not ok then
					error(err, 0)
				end
			end)
		end
	)
end
