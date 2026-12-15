--!strict
-- PET-02: evolution of duplicates (GAME_SPEC R9).
-- Unit (pure Shared/Logic/PetLogic): AC1 plan (3 identical ★1 pets, one locked -> rejected; after
-- unlocking -> 1 ★2 with the largest size of the three), the matching rules (species, variant, star;
-- size may differ (visual only since rev 51; the season stamp is gone); locked, bound, in trade and
-- ★5 refused),
-- malformed requests, the ★1 ->
-- ★5 chain with x2 income per star, and the set the Collection panel proposes.
-- Engine (Play with a player, through QA runTests): AC1 through Pets.handleAction and Pets.evolve on
-- the live QA profile: rejected while one is locked (state unchanged, no save), then 1 ★2 with a new
-- id and the largest size, the 3 removed, one save, one place inherited (R40),
-- EvolveDone logged; a second evolution through the handler with two exhibited inputs keeps the
-- lower slot and refills the other. The profile is restored afterwards.

local QaTarget = require(script.Parent.QaTarget) :: any
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local PetLogic = require(Shared.Logic.PetLogic) :: any
local SparkDisplay = require(Shared.Config.SparkDisplay) :: any
local EconomyLogic = require(Shared.Logic.EconomyLogic) :: any
local Economy = require(Shared.Config.Economy) :: any
local PetsConfig = require(Shared.Config.Pets) :: any
local UiText = require(Shared.Config.UiText) :: any

local NAN = 0 / 0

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

local function rec(id: string, sp: string, sz: number, locked: boolean?): any
	return {
		id = id,
		sp = sp,
		sz = sz,
		va = "normal",
		stars = 1,
		lk = locked == true,
		bd = false,
		src = "qa",
		at = 0,
	}
end

local function guid(): string
	return HttpService:GenerateGUID(false)
end

local function count(t: { [any]: any }): number
	local n = 0
	for _ in t do
		n += 1
	end
	return n
end

local function near(a: number, b: number): boolean
	return math.abs(a - b) <= 1e-9 * math.max(1, math.abs(b))
end

-- QA 2026-12-05 eve: Studio counted 27 pets where this test expected 28 (not reproducible offline: no
-- engine GUIDs). The engine checks compare the collection's ids before and after, so a failure names
-- the pet that came or went beyond the evolve (species, source, stars) instead of a bare count.
local function idSet(pets: { [string]: any }): { [string]: boolean }
	local out = {}
	for id in pets do
		out[id] = true
	end
	return out
end
local function changes(
	before: { [string]: boolean },
	pets: { [string]: any },
	gone: { string },
	came: { string }
): string
	local wantGone, wantCame = {}, {}
	for _, id in gone do
		wantGone[id] = true
	end
	for _, id in came do
		wantCame[id] = true
	end
	local odd = {}
	local function describe(id: string, r: any): string
		return if type(r) == "table" then `{id} ({r.sp}, {r.src}, {r.stars} stars)` else id
	end
	for id in before do
		if pets[id] == nil and not wantGone[id] then
			table.insert(odd, "also gone " .. id)
		elseif pets[id] ~= nil and wantGone[id] then
			table.insert(odd, "still there " .. describe(id, pets[id]))
		end
	end
	for id, r in pets do
		if not before[id] and not wantCame[id] then
			table.insert(odd, "also came " .. describe(id, r))
		end
	end
	for id in wantCame do
		if pets[id] == nil then
			table.insert(odd, "missing " .. id)
		end
	end
	table.sort(odd)
	return if #odd == 0 then "ok" else table.concat(odd, "; ")
end

-- AC1 collection: three identical ★1 Commons (sizes differ), B locked.
local function fixture(): any
	local sp = speciesOf("common")
	return {
		pets = { A = rec("A", sp, 0.9), B = rec("B", sp, 1.4, true), C = rec("C", sp, 1.1) },
		exhibit = {},
		followers = {},
	}
end

return function(t: any)
	t.test("PET-02 evolution highlights agree with offers across filters, locks and trades", function()
		local profile = fixture()
		local all = profile.pets
		profile.exhibit["1"], profile.followers[1] = "A", "C"
		local g = PetLogic.guards(profile, {})
		t.expect(next(PetLogic.evolveReady(all, g))).toBe(nil)
		all.B.lk = false
		for _, id in { "extra", "locked", "bound", "held", "trade", "max", "color", "other" } do
			all[id] = table.clone(all.A)
			all[id].id = id
		end
		all.locked.lk, all.bound.bd, all.held.fz = true, true, true
		g.trade.trade = true
		all.max.stars, all.color.va, all.other.sp = PetLogic.MAX_STAR, "golden", "other_species"
		local ready = PetLogic.evolveReady(all, g)
		t.expect(count(ready)).toBe(4)
		for id in all do
			t.expect(ready[id] == true).toBe(PetLogic.evolvePicks(all, id, g.trade).ids ~= nil)
		end
		all.A.lk, all.B.lk = true, true
		t.expect(next(PetLogic.evolveReady(all, g))).toBe(nil)
		all.A.lk, all.B.lk, g.hold = false, false, true
		t.expect(next(PetLogic.evolveReady(all, g))).toBe(nil)
	end)

	t.test("PET-02-AC1 unit: one locked of 3 identical ★1 is rejected; unlocked they give one ★2", function()
		local profile = fixture()
		local plan, why = PetLogic.planEvolve(profile, { "A", "B", "C" })
		t.expect(plan).toBe(nil)
		t.expect(why).toBe("locked")
		-- the panel does not even offer it: 2 of 3 usable, one matching pet locked
		local offer = PetLogic.evolvePicks(profile.pets, "A")
		t.expect(offer.ids).toBe(nil)
		t.expect(offer.have).toBe(2)
		t.expect(offer.need).toBe(3)
		t.expect(offer.reason).toBe("need more")
		t.expect(offer.lockedMatches).toBe(1)
		t.expect(PetLogic.evolvePicks(profile.pets, "B").reason).toBe("locked")

		profile.pets.B.lk = false
		plan, why = PetLogic.planEvolve(profile, { "A", "B", "C" })
		t.expect(why).toBe(nil)
		t.expect(table.concat(plan.ids, ",")).toBe("A,B,C")
		t.expect(plan.result.stars).toBe(2)
		t.expect(plan.result.sz).toBe(1.4) -- the largest of 0.9, 1.4, 1.1
		t.expect(plan.result.sp).toBe(profile.pets.A.sp)
		t.expect(plan.result.va).toBe("normal")
		t.expect(plan.result.st).toBe(nil)
		t.expect(plan.slot).toBe(nil)
		t.expect(#plan.cleared).toBe(0)
		t.expect(plan.follower).toBe(false)
		-- planning changes nothing
		t.expect(count(profile.pets)).toBe(3)
		-- now the panel offers exactly these three
		local ready = PetLogic.evolvePicks(profile.pets, "A")
		t.expect(ready.reason).toBe(nil)
		t.expect(table.concat(ready.ids, ",")).toBe("A,C,B") -- the chosen pet, then the smallest
	end)

	t.test("PET-02 unit: partners are the lowest Spark grades; the confirm names a lost A or better", function()
		-- owner 2026-12-04: "merging pets must not unpredictably destroy a high Spark"
		local profile = fixture()
		local pets = profile.pets
		pets.B.lk = false
		local sp = pets.A.sp
		pets.A.sk, pets.B.sk, pets.C.sk = 4, 8, 7 -- C, S, A
		pets.D = { sp = sp, sz = 1, va = "normal", stars = 1, at = 9, sk = 2 } -- D
		pets.E = { sp = sp, sz = 0.5, va = "normal", stars = 1, at = 1, sk = 6 } -- B, the smallest
		for _ = 1, 3 do
			t.expect(table.concat(PetLogic.evolvePicks(pets, "A").ids, ",")).toBe("A,D,E")
		end
		t.expect(PetLogic.evolveLoss(pets, { "A", "D", "E" })).toBe(4) -- C: nothing high is lost
		t.expect(PetLogic.evolveLoss(pets, { "A", "B", "C" })).toBe(7) -- S stays, A is used up
		t.expect(PetLogic.evolveLoss(pets, { "A", "B", "C" }) >= SparkDisplay.EVOLVE_WARN_FROM).toBe(true)
		t.expect(PetLogic.evolveLoss(pets, { "B" })).toBe(0)
		-- the result keeps the best grade of the three it was given
		local plan = PetLogic.planEvolve(profile, { "A", "B", "C" })
		t.expect(plan and plan.result.sk).toBe(8)
	end)

	t.test("PET-02 unit: species, variant and star must match; size may differ", function()
		local other = speciesOf("common", 1)
		local cases: { { field: string, value: any, why: string } } = {
			{ field = "sp", value = other, why = "no match" },
			{ field = "va", value = "frost", why = "no match" },
			{ field = "stars", value = 2, why = "no match" },
			{ field = "bd", value = true, why = "bound" },
		}
		for i, case in cases do
			local profile = fixture()
			profile.pets.B.lk = false
			profile.pets.C[case.field] = case.value
			local plan, why = PetLogic.planEvolve(profile, { "A", "B", "C" })
			if plan ~= nil or why ~= case.why then
				error(`case {i}: expected {case.why}, got {tostring(why)}`)
			end
		end
		-- already at the top star
		local maxed = fixture()
		for _, r in maxed.pets do
			r.lk = false
			r.stars = PetLogic.MAX_STAR
		end
		t.expect(select(2, PetLogic.planEvolve(maxed, { "A", "B", "C" }))).toBe("max stars")
		-- offered in an open trade
		local traded = fixture()
		traded.pets.B.lk = false
		t.expect(select(2, PetLogic.planEvolve(traded, { "A", "B", "C" }, { C = true }))).toBe("in trade")
		-- ★4 -> ★5; Frost stays Frost. Rev 51: the season stamp is gone, so a saved `st` on an input
		-- (Data/Migrate drops it on load) neither blocks the match nor reaches the result
		local top = fixture()
		for _, r in top.pets do
			r.lk = false
			r.stars = 4
			r.va = "frost"
		end
		top.pets.C.st = "s1"
		top.pets.A.st = "s2"
		for _, order in { { "C", "A", "B" }, { "A", "B", "C" }, { "B", "A", "C" } } do
			local plan = PetLogic.planEvolve(top, order)
			t.expect(plan.result.stars).toBe(5)
			t.expect(plan.result.va).toBe("frost")
			t.expect(plan.result.st).toBe(nil)
			t.expect(plan.result.sz).toBe(1.4)
		end
		-- exhibited and following inputs may evolve: the plan names the lowest slot (numeric order) and
		-- the follower role (R40: Logic/PlaceLogic.placeEvolved gives the result one of them), the other
		-- slots are freed
		local linked = fixture()
		linked.pets.B.lk = false
		linked.exhibit = { ["10"] = "A", ["2"] = "C", ["1"] = "X", ["3"] = "B" }
		linked.followers = { "A" }
		local lp = PetLogic.planEvolve(linked, { "A", "B", "C" })
		t.expect(lp.slot).toBe("2")
		table.sort(lp.cleared)
		t.expect(table.concat(lp.cleared, ",")).toBe("10,3")
		t.expect(lp.follower).toBe(true)
	end)

	t.test("PET-02 unit: malformed evolve requests are rejected whole", function()
		local profile = fixture()
		profile.pets.B.lk = false
		local long = string.rep("a", PetLogic.UID_MAX + 1)
		local cases: { { any } } = {
			{ NAN, "args" },
			{ "A", "args" },
			{ 5, "args" },
			{ {}, "args" },
			{ { "A", "B" }, "args" },
			{ { "A", "B", "C", "A" } :: { any }, "args" },
			{ { "A", "B", NAN } :: { any }, "args" },
			{ { "A", "B", math.huge } :: { any }, "args" },
			{ { "A", "B", { "C" } } :: { any }, "args" },
			{ { a = "A", b = "B", c = "C" }, "args" },
			{ { [1] = "A", [2] = "B", [4] = "C" }, "args" },
			{ { [0] = "A", [1] = "B", [2] = "C" }, "args" },
			{ { [1] = "A", [1.5] = "B", [2] = "C" } :: { any }, "args" },
			{ { "A", "B", "" }, "args" },
			{ { "A", "B", long }, "args" },
			{ { "A", "A", "B" }, "duplicate" },
			{ { "A", "B", guid() }, "not owned" },
		}
		for i, case in cases do
			local plan, why = PetLogic.planEvolve(profile, case[1])
			if plan ~= nil or why ~= case[2] then
				error(`case {i}: expected {case[2]}, got {tostring(why)}`)
			end
		end
		t.expect(count(profile.pets)).toBe(3)
	end)

	t.test("PET-02 unit: 81 ★1 evolve into one ★5 that keeps the largest size; x2 income per star", function()
		local sp = speciesOf("rare")
		local pets: { [string]: any } = {}
		for i = 1, 81 do
			local id = `P{i}`
			pets[id] = rec(id, sp, 0.8 + (i % 7) * 0.1)
			pets[id].at = i
		end
		pets.P40.sz = 2.6
		local profile = { pets = pets, exhibit = {}, followers = {} }
		local made, evolutions = 0, 0
		local progress = true
		while progress do
			progress = false
			local ids = {}
			for id in pets do
				table.insert(ids, id)
			end
			table.sort(ids)
			for _, id in ids do
				local offer = pets[id] and PetLogic.evolvePicks(pets, id)
				if offer and offer.ids then
					local plan, why = PetLogic.planEvolve(profile, offer.ids)
					t.expect(why).toBe(nil)
					for _, used in plan.ids do
						pets[used] = nil
					end
					made += 1
					local newId = `E{made}`
					local r = plan.result
					pets[newId] = {
						id = newId,
						sp = r.sp,
						sz = r.sz,
						va = r.va,
						stars = r.stars,
						lk = false,
						bd = false,
						src = "evolve",
						at = 100 + made,
					}
					evolutions += 1
					progress = true
					break
				end
			end
		end
		t.expect(evolutions).toBe(27 + 9 + 3 + 1)
		t.expect(count(pets)).toBe(1)
		local _, last = next(pets)
		t.expect(last.stars).toBe(5)
		t.expect(last.sz).toBe(2.6) -- the largest of all 81 survives every step
		t.expect(PetLogic.evolvePicks(pets, last.id).reason).toBe("max stars")
		-- income: each star multiplies by 2 (GAME_SPEC §3 income formula, EconomyData evolution)
		t.expect(Economy.STAR_INCOME).toBe(2)
		local species = PetsConfig.byId[sp]
		for stars = 2, 5 do
			local hi = EconomyLogic.petIncome({ sp = sp, sz = 1.3, va = "golden", stars = stars }, species)
			local lo = EconomyLogic.petIncome({ sp = sp, sz = 1.3, va = "golden", stars = stars - 1 }, species)
			if not near(hi / lo, 2) then
				error(`star {stars}: income ratio {hi / lo}`)
			end
		end
		-- three ★5 never evolve
		local fives = fixture()
		for _, r in fives.pets do
			r.lk = false
			r.stars = 5
		end
		t.expect(select(2, PetLogic.planEvolve(fives, { "A", "B", "C" }))).toBe("max stars")
	end)

	t.test("PET-02 unit: the panel proposes the chosen pet plus the two smallest usable matches", function()
		local sp = speciesOf("common")
		local pets: { [string]: any } = {
			A = rec("A", sp, 1.5),
			B = rec("B", sp, 0.9),
			C = rec("C", sp, 1.2),
			D = rec("D", sp, 0.8, true), -- locked
			E = rec("E", sp, 0.8), -- bound
			F = rec("F", sp, 0.8), -- in a trade
			G = rec("G", sp, 0.8), -- another variant
			H = rec("H", sp, 0.8), -- another star
		}
		pets.E.bd = true
		pets.G.va = "golden"
		pets.H.stars = 2
		local trade = { F = true }
		local offer = PetLogic.evolvePicks(pets, "A", trade)
		t.expect(table.concat(offer.ids, ",")).toBe("A,B,C")
		t.expect(offer.lockedMatches).toBe(1)
		-- equal size: the older one goes first; the choice is the same every time
		pets.I = rec("I", sp, 0.9)
		pets.I.at = -5
		for _ = 1, 3 do
			t.expect(table.concat(PetLogic.evolvePicks(pets, "A", trade).ids, ",")).toBe("A,I,B")
		end
		-- the proposed set passes the server plan with the same trade set
		local plan, why = PetLogic.planEvolve({ pets = pets, exhibit = {}, followers = {} }, { "A", "I", "B" }, trade)
		t.expect(why).toBe(nil)
		t.expect(plan.result.sz).toBe(1.5)
		-- the chosen pet itself blocked: says why
		t.expect(PetLogic.evolvePicks(pets, "E", trade).reason).toBe("bound")
		t.expect(PetLogic.evolvePicks(pets, "F", trade).reason).toBe("in trade")
		t.expect(PetLogic.evolvePicks(pets, "missing", trade).reason).toBe("not owned")
		t.expect(PetLogic.evolvePicks(pets, "G", trade).reason).toBe("need more")
	end)

	t.test("PET-02 unit: every evolve reason and panel line has text", function()
		for _, reason in
			{ "locked", "bound", "in trade", "no match", "max stars", "not owned", "duplicate", "cooldown" }
		do
			t.expect(type(UiText.reason[reason])).toBe("string")
		end
		local T = UiText.collection
		for _, block in { "locked", "bound", "in trade", "no match" } do
			t.expect(type(T.evolveBlocked[block])).toBe("string")
		end
		t.expect(string.format(T.evolveN, 2, 3)).toBe("Evolve 2/3")
		t.expect(string.format(T.evolveTitle, 2)).toBe("Evolve to 2 stars?")
		t.expect(type(string.format(T.evolveBody, 3, "Birchling Fawn", tostring(Economy.STAR_INCOME)))).toBe("string")
		t.expect(type(string.format(T.evolved, 2))).toBe("string")
		t.expect(type(string.format(T.evolveNeed, 3))).toBe("string")
		t.expect(type(string.format(T.evolveLocked, 1))).toBe("string")
		t.expect(PetLogic.EVOLVE_INPUTS).toBe(3)
		t.expect(PetLogic.MAX_STAR).toBe(5)
	end)

	t.test("PET-02-AC1 engine: rejected while one is locked; unlocked, one ★2 replaces the three", function()
		local p = QaTarget.player()
		if not RunService:IsRunning() or not p then
			t.skip("needs Play with a player")
		end
		local Server = ServerScriptService.Server
		local Pets = require(Server.Systems.Pets) :: any
		local Sync = require(Server.Systems.Sync) :: any
		local Exhibit = require(Server.Systems.Exhibit) :: any
		local PlayerData = require(Server.Data.PlayerData) :: any
		local Analytics = require(Server.Analytics) :: any
		local RateLimit = require(Server.Net.RateLimit) :: any
		local profile = PlayerData.get(p)
		t.expect(profile ~= nil).toBe(true)
		PlayerData.markQA(p)
		RateLimit.clear(p)
		local saved = {
			pets = PlayerData.deepCopy(profile.pets),
			exhibit = PlayerData.deepCopy(profile.exhibit),
			followers = table.clone(profile.followers),
			followSlots = profile.followSlots,
			album = PlayerData.deepCopy(profile.album),
			stats = PlayerData.deepCopy(profile.stats),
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
		local function evolveEvents(): { any }
			local out = {}
			for _, e in events do
				if e.name == "EvolveDone" then
					table.insert(out, e)
				end
			end
			return out
		end
		local ok, err = pcall(function()
			t.expect(Pets.hasRoom(p, 7 + Exhibit.slotCount(p))).toBe(true)
			local sp = speciesOf("common")
			local function grant(sz: number): any
				local r = Pets.grant(p, { sp = sp, sz = sz, va = "normal" }, "qa")
				t.expect(r ~= nil).toBe(true)
				return r
			end
			local a, b, c = grant(0.9), grant(1.4), grant(1.1)
			local three = { a.id, b.id, c.id }

			-- one locked: rejected, nothing changes, no save
			t.expect((Pets.handleAction(p, "lock", b.id, true))).toBe(true)
			local n0 = Pets.count(profile)
			local ids0 = idSet(profile.pets)
			local s0 = PlayerData.saveRequests(p)
			local f0 = profile.stats.fused
			local okE, whyE = Pets.evolve(p, three)
			t.expect(okE).toBe(false)
			t.expect(whyE).toBe("locked")
			local okH, whyH = Pets.handleAction(p, "evolve", three)
			t.expect(okH).toBe(false)
			t.expect(whyH).toBe("locked")
			-- forged, foreign, NaN, short and repeated sets change nothing either
			for _, bad in
				{ NAN, { a.id, c.id }, { a.id, c.id, guid() }, { a.id, a.id, c.id }, { a.id, c.id, NAN } } :: { any }
			do
				t.expect((Pets.evolve(p, bad))).toBe(false)
			end
			t.expect((Pets.handleAction(p, "evolve", three, "extra"))).toBe(false)
			t.expect(changes(ids0, profile.pets, {}, {})).toBe("ok")
			t.expect(Pets.count(profile)).toBe(n0)
			for _, id in three do
				t.expect(profile.pets[id] ~= nil).toBe(true)
			end
			t.expect(PlayerData.saveRequests(p)).toBe(s0)
			t.expect(profile.stats.fused).toBe(f0)
			t.expect(#evolveEvents()).toBe(0)

			-- unlocked, B on exhibit slot 1 and C following: evolve gives one ★2 that follows in C's
			-- place (R40: one place per pet); slot 1 is freed and refilled like after a catch
			t.expect((Pets.handleAction(p, "lock", b.id, false))).toBe(true)
			table.clear(profile.exhibit) -- the grants' fill placed them; a known start
			profile.exhibit["1"] = b.id
			profile.followSlots = 1
			t.expect((Pets.follow(p, c.id, true))).toBe(true)
			local okY, whyY, record = Pets.evolve(p, three)
			t.expect(okY).toBe(true)
			t.expect(whyY).toBe(nil)
			for _, id in three do
				t.expect(record.id ~= id).toBe(true)
				t.expect(profile.pets[id]).toBe(nil)
			end
			t.expect(profile.pets[record.id]).toBe(record)
			t.expect(record.stars).toBe(2)
			t.expect(record.sz).toBe(1.4)
			t.expect(record.sp).toBe(sp)
			t.expect(record.va).toBe("normal")
			t.expect(record.src).toBe("evolve")
			t.expect(record.lk).toBe(false)
			t.expect(record.bd).toBe(false)
			t.expect(changes(ids0, profile.pets, three, { record.id })).toBe("ok")
			t.expect(Pets.count(profile)).toBe(n0 - 2)
			t.expect(PlayerData.saveRequests(p)).toBe(s0 + 1)
			t.expect(profile.stats.fused).toBe(f0 + 1)
			t.expect(table.concat(profile.followers, ",")).toBe(record.id)
			t.expect(profile.exhibit["1"] ~= record.id and profile.exhibit["1"] ~= b.id).toBe(true)
			for _, id in profile.exhibit do
				t.expect(profile.pets[id] ~= nil and id ~= record.id).toBe(true)
			end
			local species = PetsConfig.byId[sp]
			-- the same Spark grade on both sides (spec rev 39: the result keeps the best of the three,
			-- here the C+ of grants without a grade), so the ratio is the star step alone
			local before =
				EconomyLogic.petIncome({ sp = sp, sz = 1.4, va = "normal", stars = 1, sk = record.sk }, species)
			t.expect(near(EconomyLogic.petIncome(record, species), 2 * before)).toBe(true)
			local logged = evolveEvents()
			t.expect(#logged).toBe(1)
			t.expect(logged[1].value).toBe(2)

			-- the same request again: the inputs are gone, nothing more happens
			t.expect(select(2, Pets.evolve(p, three))).toBe("not owned")
			t.expect(Pets.count(profile)).toBe(n0 - 2)
			t.expect(PlayerData.saveRequests(p)).toBe(s0 + 1)

			-- through the remote handler, two inputs on the exhibit: the result keeps the lower slot,
			-- the other slot is refilled from the unplaced pets and no slot points at a removed pet.
			-- Every other active slot holds a filler, so slot 3 is the only one the refill can take
			-- (the grants' fill and R40's freed slots would otherwise use `spare` elsewhere)
			local d, e, f, spare = grant(1.0), grant(1.2), grant(0.95), grant(1.05)
			local trio = { d.id, e.id, f.id }
			local active = Exhibit.slotCount(p)
			local fillers = {}
			for i = 1, active - 2 do
				fillers[i] = grant(0.9)
			end
			table.clear(profile.exhibit)
			local k = 0
			for slot = 1, active do
				if slot ~= 2 and slot ~= 3 then
					k += 1
					profile.exhibit[tostring(slot)] = fillers[k].id
				end
			end
			profile.exhibit["2"] = d.id
			profile.exhibit["3"] = e.id
			local n1 = Pets.count(profile)
			local ids1 = idSet(profile.pets)
			local okR, whyR = Pets.handleAction(p, "evolve", trio)
			t.expect(okR).toBe(true)
			t.expect(whyR).toBe(nil)
			t.expect(changes(ids1, profile.pets, trio, { profile.exhibit["2"] })).toBe("ok")
			t.expect(Pets.count(profile)).toBe(n1 - 2)
			t.expect(PlayerData.saveRequests(p)).toBe(s0 + 2)
			local second = profile.pets[profile.exhibit["2"]]
			t.expect(second ~= nil).toBe(true)
			t.expect(second.stars).toBe(2)
			t.expect(second.sz).toBe(1.2)
			t.expect(second.src).toBe("evolve")
			local refill = profile.exhibit["3"]
			t.expect(refill ~= nil).toBe(true) -- at least `spare` was unplaced
			t.expect(refill ~= e.id and refill ~= second.id).toBe(true)
			t.expect(profile.pets[refill] ~= nil).toBe(true)
			for _, id in profile.exhibit do
				t.expect(profile.pets[id] ~= nil).toBe(true)
			end
			t.expect(profile.pets[spare.id] ~= nil).toBe(true)
			t.expect(#evolveEvents()).toBe(2)
		end)
		Analytics.setBackend(nil)
		profile.pets = saved.pets
		profile.exhibit = saved.exhibit
		profile.followers = saved.followers
		profile.followSlots = saved.followSlots
		RateLimit.clear(p)
		profile.album = saved.album
		profile.stats = saved.stats
		Sync.petsFull(p)
		Sync.markDirty(p)
		Exhibit.refresh(p)
		if not ok then
			error(err, 0)
		end
	end)
end
