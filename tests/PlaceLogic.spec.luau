--!strict
-- FOL-01 (GAME_SPEC R40, rev 60): one place per pet: Following, On show or Stored.
-- AC1 (pure part): the version 2 -> 3 follower migration and the load repair of `followers` and
-- `followSlots` (Logic/PlaceLogic; Data.spec runs the same fixtures through Data/Migrate).
-- AC3: 500 random operations over a pure model of the server paths (the catch with its free-slot
-- fill, Follow, Base, Store, pedestal place and remove, Show best, evolution, bulk release, Keep best,
-- a trade apply that sends and receives pets, QA followSlots) keep every pet in exactly one place.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local PlaceLogic = require(Shared.Logic.PlaceLogic) :: any
local ExhibitLogic = require(Shared.Logic.ExhibitLogic) :: any
local PetLogic = require(Shared.Logic.PetLogic) :: any
local PetsConfig = require(Shared.Config.Pets) :: any

local function rec(id: string, extra: { [string]: any }?): any
	local r = { id = id, sp = PetsConfig.list[1].id, sz = 1, va = "normal", stars = 1, lk = false, bd = false }
	for k, v in (extra or {}) :: { [string]: any } do
		r[k] = v
	end
	return r
end

local function has(list: { string }, field: string): boolean
	for _, s in list do
		if string.find(s, field, 1, true) == 1 then
			return true
		end
	end
	return false
end

return function(t: any)
	t.test("FOL-01-AC1 version 2 follower becomes followers (stored, on show, none, unknown)", function()
		-- (a) the follower is a stored pet
		local a: any = { pets = { p1 = rec("p1"), p2 = rec("p2") }, exhibit = { ["1"] = "p2" }, follower = "p1" }
		PlaceLogic.migrateFollower(a)
		t.expect(#a.followers).toBe(1)
		t.expect(a.followers[1]).toBe("p1")
		t.expect(a.followSlots).toBe(1)
		t.expect(a.follower).toBe(nil)
		-- (b) the follower is also on the exhibit: it stays on its slot and stops following
		local b: any = { pets = { p1 = rec("p1") }, exhibit = { ["2"] = "p1" }, follower = "p1" }
		PlaceLogic.migrateFollower(b)
		t.expect(#b.followers).toBe(0)
		t.expect(b.exhibit["2"]).toBe("p1")
		-- (c) no follower, an unknown id, garbage values
		for _, old in { "", "ghost", 42, true, {} } :: { any } do
			local c: any = { pets = { p1 = rec("p1") }, exhibit = {}, follower = old }
			PlaceLogic.migrateFollower(c)
			t.expect(#c.followers).toBe(0)
			t.expect(c.followSlots).toBe(1)
			t.expect(c.follower).toBe(nil)
		end
		-- broken containers do not throw
		local d: any = { pets = "x", exhibit = 5, follower = "p1" }
		PlaceLogic.migrateFollower(d)
		t.expect(#d.followers).toBe(0)
		-- running it again changes nothing (idempotent: no `follower` key, followers kept)
		PlaceLogic.migrateFollower(a)
		t.expect(table.concat(a.followers, ",")).toBe("p1")
		t.expect(a.followSlots).toBe(1)
	end)

	t.test("FOL-01-AC1 version 3 repair: follow slots 1..5, followers owned, not shown, unique, in order", function()
		local cases: { { any } } =
			{ { 7.5, 5 }, { 0 / 0, 1 }, { "x", 1 }, { 2.4, 2 }, { -3, 1 }, { math.huge, 1 }, { 3, 3 } }
		for _, case in cases do
			local data: any = { pets = {}, exhibit = {}, followers = {}, followSlots = case[1] }
			PlaceLogic.repair(data)
			t.expect(data.followSlots).toBe(case[2])
		end
		local data: any = {
			pets = { a = rec("a"), b = rec("b"), c = rec("c"), d = rec("d"), e = rec("e") },
			exhibit = { ["1"] = "c" },
			followers = { "a", "a", "ghost", "c", "b", 7, "d", "e" } :: { any },
			followSlots = 3,
		}
		local repaired = PlaceLogic.repair(data)
		t.expect(table.concat(data.followers, ",")).toBe("a,b,d")
		t.expect(data.exhibit["1"]).toBe("c")
		-- every drop is logged with its reason
		t.expect(has(repaired, "followers[2] duplicate")).toBe(true)
		t.expect(has(repaired, "followers[3] not owned")).toBe(true)
		t.expect(has(repaired, "followers[4] on show")).toBe(true)
		t.expect(has(repaired, "followers[6] not an id")).toBe(true)
		t.expect(has(repaired, "followers[8] over slots")).toBe(true)
		-- a clean profile reports nothing
		t.expect(#PlaceLogic.repair(data)).toBe(0)
		-- not a table
		local bad: any = { pets = {}, exhibit = {}, followers = "a", followSlots = 1 }
		t.expect(has(PlaceLogic.repair(bad), "followers")).toBe(true)
		t.expect(#bad.followers).toBe(0)
	end)

	-- Codex audit A8 (2026-12-04): with trade-lock state set, following a second pet stored an offered
	-- follower to make room, and Show best dropped an offered pet from its slot. An offered pet keeps
	-- its place until the trade ends (R40), in both paths.
	t.test("audit A8 an offered follower is never stored to make room; Show best keeps offered pets", function()
		local profile: any = {
			pets = { a = rec("a"), b = rec("b"), c = rec("c") },
			exhibit = {},
			followers = { "a" },
			followSlots = 1,
		}
		local trade = { a = true }
		-- one slot, its follower offered: nothing can make room
		local ok, why, moved = PlaceLogic.follow(profile, "b", trade)
		t.expect(`{ok}|{why}|{moved.changed}`).toBe("false|slots|false")
		t.expect(table.concat(profile.followers, ",")).toBe("a")
		-- two slots, the longest follower offered: the next one is stored instead
		profile.followSlots = 2
		profile.followers = { "a", "c" }
		ok, why, moved = PlaceLogic.follow(profile, "b", trade)
		t.expect(`{ok}|{why}|{moved.stored}`).toBe("true|nil|c")
		t.expect(table.concat(profile.followers, ",")).toBe("a,b")
		-- without a trade the longest follower goes, as before
		ok, why, moved = PlaceLogic.follow(profile, "c", nil)
		t.expect(`{ok}|{moved.stored}`).toBe("true|a")

		-- Show best: the offered weak pet keeps slot 1, the strongest other pet takes the one free slot
		local function incomeOf(r: any): number
			return r.inc
		end
		local pets = {
			weak = rec("weak", { inc = 1 }),
			mid = rec("mid", { inc = 5 }),
			strong = rec("strong", { inc = 9 }),
			old = rec("old", { inc = 2 }),
		}
		local offered = { weak = true, old = true }
		local function locked(id: string): boolean
			return offered[id] == true
		end
		local map, changed =
			ExhibitLogic.best({ ["1"] = "weak", ["2"] = "mid", ["5"] = "old" }, pets, 2, incomeOf, locked, locked)
		t.expect(changed).toBe(true)
		t.expect(`{map["1"]}|{map["2"]}|{map["5"]}`).toBe("weak|strong|old") -- old keeps its slot past the active ones
		local n = 0
		for _ in map do
			n += 1
		end
		t.expect(n).toBe(3)
		-- an offered pet not on show is never put on show; no offer: the plain Best pets
		local plain = ExhibitLogic.best({ ["1"] = "weak", ["2"] = "mid" }, pets, 2, incomeOf)
		t.expect(`{plain["1"]}|{plain["2"]}`).toBe("strong|mid")
		local none = ExhibitLogic.best({}, pets, 3, incomeOf, locked, locked)
		t.expect(`{none["1"]}|{none["2"]}|{none["3"]}`).toBe("strong|mid|nil")
	end)

	t.test("FOL-01-AC3 500 random operations keep one place per pet", function()
		local species = { PetsConfig.list[1].id, PetsConfig.list[2].id }
		local function incomeOf(r: any): number
			return r.inc or 1
		end
		local evolved, follows, released = 0, 0, 0
		for seed = 1, 5 do
			local rng = Random.new(seed)
			local profile: any = { pets = {}, exhibit = {}, followers = {}, followSlots = seed }
			local active = 2 + seed
			local trade: { [string]: boolean } = {}
			local nextId = 0
			local function newPet(): string
				nextId += 1
				local id = `s{seed}p{nextId}`
				profile.pets[id] = rec(id, {
					sp = species[rng:NextInteger(1, 2)],
					stars = rng:NextInteger(1, 2),
					inc = rng:NextInteger(1, 50),
					lk = rng:NextNumber() < 0.1,
				})
				return id
			end
			local function ids(): { string }
				local out = {}
				for id in profile.pets do
					table.insert(out, id)
				end
				table.sort(out)
				return out
			end
			local function any(): string?
				local all = ids()
				return if #all > 0 then all[rng:NextInteger(1, #all)] else nil
			end
			local function skip(id: string): boolean
				return PlaceLogic.isFollowing(profile, id) or trade[id] == true
			end
			local function followerSet(): { [string]: boolean }
				return PlaceLogic.followerSet(profile)
			end
			local function noNewFollowers(before: { [string]: boolean }, what: string)
				for id in followerSet() do
					if not before[id] then
						error(`{what} made {id} follow`)
					end
				end
			end
			local function check(step: number, what: string)
				local shown: { [string]: boolean } = {}
				for slot, id in profile.exhibit do
					if type(profile.pets[id]) ~= "table" then
						error(`step {step} {what}: exhibit[{slot}] {id} is not owned`)
					end
					shown[id] = true
				end
				local seen: { [string]: boolean } = {}
				for _, id in profile.followers do
					if type(profile.pets[id]) ~= "table" then
						error(`step {step} {what}: follower {id} is not owned`)
					elseif shown[id] then
						error(`step {step} {what}: {id} follows and is on show`)
					elseif seen[id] then
						error(`step {step} {what}: {id} follows twice`)
					end
					seen[id] = true
				end
				if #profile.followers > PlaceLogic.slots(profile.followSlots) then
					error(`step {step} {what}: {#profile.followers} followers over {profile.followSlots} slots`)
				end
			end
			for _ = 1, 6 do
				newPet()
			end
			local counts: { [string]: number } = {}
			for step = 1, 500 do
				-- the open trade offer changes now and then
				if rng:NextNumber() < 0.15 then
					table.clear(trade)
					for _ = 1, rng:NextInteger(0, 2) do
						local id = any()
						if id then
							trade[id] = true
						end
					end
				end
				local op = rng:NextInteger(1, 12)
				local what = ""
				local before = followerSet()
				-- audit A8: an offered pet keeps its place (and its slot) until the trade ends
				local offeredAt: { [string]: string } = {}
				for id in trade do
					if profile.pets[id] then
						offeredAt[id] = `{PlaceLogic.placeOf(profile, id)}:{PlaceLogic.slotOf(profile, id) or ""}`
					end
				end
				local function offeredKept(n: number, label: string)
					for id, at in offeredAt do
						local now = `{PlaceLogic.placeOf(profile, id)}:{PlaceLogic.slotOf(profile, id) or ""}`
						if now ~= at then
							error(`step {n} {label}: offered {id} moved from {at} to {now}`)
						end
					end
				end
				if op == 1 then
					what = "catch"
					newPet()
					profile.exhibit = ExhibitLogic.fill(profile.exhibit, profile.pets, active, incomeOf, skip)
					noNewFollowers(before, what)
				elseif op == 2 then
					what = "follow"
					local id = any()
					if id then
						local ok, reason = PlaceLogic.follow(profile, id, trade)
						t.expect(ok or reason == "trade" or reason == "slots").toBe(true)
						offeredKept(step, what)
						if ok then
							follows += 1
							t.expect(PlaceLogic.isFollowing(profile, id)).toBe(true)
							t.expect(PlaceLogic.slotOf(profile, id)).toBe(nil)
						end
					end
				elseif op == 3 then
					what = "base"
					local id = any()
					local target = ExhibitLogic.showTarget(profile.exhibit, profile.pets, active, incomeOf)
					if
						id
						and target
						and ExhibitLogic.checkPlace(profile.pets, id, target, active, function(x: string)
							return trade[x] == true
						end)
					then
						profile.exhibit = ExhibitLogic.place(profile.exhibit, id, target)
						PlaceLogic.toShow(profile, id)
						t.expect(PlaceLogic.placeOf(profile, id)).toBe("show")
					end
				elseif op == 4 then
					what = "store"
					local id = any()
					if id then
						PlaceLogic.store(profile, id)
						t.expect(PlaceLogic.placeOf(profile, id)).toBe("stored")
					end
				elseif op == 5 then
					what = "pedestal place"
					local id = any()
					local slot = rng:NextInteger(1, active + 1)
					if
						id
						and ExhibitLogic.checkPlace(profile.pets, id, slot, active, function(x: string)
							return trade[x] == true
						end)
					then
						profile.exhibit = ExhibitLogic.place(profile.exhibit, id, slot)
						PlaceLogic.toShow(profile, id)
					end
				elseif op == 6 then
					what = "pedestal remove"
					profile.exhibit[tostring(rng:NextInteger(1, active))] = nil
				elseif op == 7 then
					what = "show best"
					profile.exhibit = ExhibitLogic.best(
						profile.exhibit,
						profile.pets,
						active,
						incomeOf,
						skip,
						function(x)
							return trade[x] == true
						end
					)
					noNewFollowers(before, what)
					offeredKept(step, what)
				elseif op == 8 then
					what = "evolve"
					local id = any()
					local offer = if id then PetLogic.evolvePicks(profile.pets, id, trade) else nil
					local plan = if offer and offer.ids then PetLogic.planEvolve(profile, offer.ids, trade) else nil
					if plan then
						-- where the result must go: following if an input followed, else the lowest slot
						local followed, lowest = false, nil :: number?
						for _, x in plan.ids do
							followed = followed or PlaceLogic.isFollowing(profile, x)
							local s = PlaceLogic.slotOf(profile, x)
							local n = if s then tonumber(s) else nil
							if n and (lowest == nil or n < lowest) then
								lowest = n
							end
						end
						nextId += 1
						local new = `s{seed}e{nextId}`
						profile.pets[new] = rec(new, plan.result)
						evolved += 1
						local place, freed = PlaceLogic.placeEvolved(profile, plan.ids, new)
						for _, x in plan.ids do
							profile.pets[x] = nil
						end
						local expect = if followed then "follow" elseif lowest then "show" else "stored"
						t.expect(place).toBe(expect)
						t.expect(PlaceLogic.placeOf(profile, new)).toBe(expect)
						if lowest and not followed then
							t.expect(PlaceLogic.slotOf(profile, new)).toBe(tostring(lowest))
						end
						if #freed > 0 then
							local beforeFill = followerSet()
							profile.exhibit = ExhibitLogic.fill(profile.exhibit, profile.pets, active, incomeOf, skip)
							noNewFollowers(beforeFill, "evolve refill")
						end
					end
				elseif op == 9 then
					what = "bulk release"
					local pick = {}
					for _, id in ids() do
						if rng:NextNumber() < 0.3 then
							table.insert(pick, id)
						end
					end
					if #pick > 0 and #ids() > 4 then
						local plan = PetLogic.planRelease(profile.pets, pick, PetLogic.guards(profile, trade))
						if plan then
							for _, id in plan.ids do
								if PlaceLogic.isFollowing(profile, id) then
									error(`release selected follower {id}`)
								end
								PlaceLogic.removePet(profile, id)
								released += 1
							end
						end
					end
				elseif op == 10 then
					what = "keep best"
					local sel = PetLogic.keepBest(
						profile.pets,
						PetLogic.guards(profile, trade),
						{ keep = 1, upTo = 99, top = true },
						incomeOf
					)
					for _, id in sel do
						if PlaceLogic.isFollowing(profile, id) then
							error(`keep best selected follower {id}`)
						end
					end
				elseif op == 11 then
					what = "trade apply"
					for id in trade do
						if profile.pets[id] then
							PlaceLogic.removePet(profile, id)
							t.expect(PlaceLogic.isFollowing(profile, id)).toBe(false)
							t.expect(PlaceLogic.slotOf(profile, id)).toBe(nil)
						end
					end
					table.clear(trade)
					for _ = 1, rng:NextInteger(0, 2) do
						newPet() -- received pets are stored
					end
					noNewFollowers(before, what)
				else
					what = "qa followSlots"
					PlaceLogic.setSlots(profile, rng:NextInteger(1, 5))
				end
				counts[what] = (counts[what] or 0) + 1
				check(step, what)
			end
			for _, op in { "catch", "follow", "base", "store", "show best", "evolve", "trade apply" } do
				t.expect((counts[op] or 0) > 10).toBe(true)
			end
		end
		-- the moves really happened, not only their attempts
		t.expect(evolved > 5 and follows > 50 and released > 20).toBe(true)
	end)
end
