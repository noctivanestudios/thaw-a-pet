--!strict
-- FOL-01-AC2 (GAME_SPEC R40, rev 60): PetFollow(uid, on).
-- Unit (pure Logic/PlaceLogic): a stored pet follows; a pet on show leaves its slot, which stays empty;
-- with every slot taken the longest-following pet is stored (with one slot: the old swap); every
-- follower in an active huddle refuses with "slots"; a pet offered in a trade with "trade"; Store.
-- Engine (Play with a player, through QA runTests): the same moves through the remote's own pipeline
-- (Guard.dispatch: Guard specs, rate, Systems/Pets.follow) on the live QA profile with follow slots 1,
-- then 2 (QA followSlots); forged requests (an unknown uid, another player's uid, NaN, a non-boolean
-- `on`, extra arguments, a pet offered in a trade, 10 requests in one second) are refused with args,
-- owned, trade and cooldown, logged, and change nothing; every accepted change shows in the Followers
-- attribute and the base income at once. Rev 126 (FOL-05-AC4): the quick follow swap PetFollow(uid,
-- true, out) through the same pipeline, and its refusals (swap, args, trade). The profile is restored.

local QaTarget = require(script.Parent.QaTarget) :: any
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local PlaceLogic = require(Shared.Logic.PlaceLogic) :: any
local FollowFormation = require(Shared.Logic.FollowFormation) :: any
local PetsConfig = require(Shared.Config.Pets) :: any

local NAN = 0 / 0

local function rec(id: string): any
	return { id = id, sp = PetsConfig.list[1].id, sz = 1, va = "normal", stars = 1, lk = false, bd = false }
end

local function speciesOf(rarity: string): string
	for _, sp in PetsConfig.list do
		if sp.rarity == rarity then
			return sp.id
		end
	end
	error(`no {rarity} species`)
end

return function(t: any)
	t.test("FOL-01-AC2 unit: follow, on show, full slots, huddles, trade and store", function()
		local profile: any = {
			pets = { a = rec("a"), b = rec("b"), c = rec("c"), d = rec("d") },
			exhibit = { ["1"] = "b", ["2"] = "d" },
			followers = {},
			followSlots = 1,
		}
		-- a stored pet follows
		local ok, why, moved = PlaceLogic.follow(profile, "a")
		t.expect(`{ok}|{why}|{moved.changed}`).toBe("true|nil|true")
		t.expect(table.concat(profile.followers, ",")).toBe("a")
		-- already following: a no-op
		ok, why, moved = PlaceLogic.follow(profile, "a")
		t.expect(`{ok}|{moved.changed}`).toBe("true|false")
		-- a pet on show leaves its slot, which stays empty; one slot: the old swap stores a
		ok, why, moved = PlaceLogic.follow(profile, "b")
		t.expect(`{ok}|{moved.freedSlot}|{moved.stored}`).toBe("true|1|a")
		t.expect(profile.exhibit["1"]).toBe(nil)
		t.expect(profile.exhibit["2"]).toBe("d")
		t.expect(table.concat(profile.followers, ",")).toBe("b")
		-- two slots: c joins; then every slot is taken and d replaces the longest-following (b)
		profile.followSlots = 2
		PlaceLogic.follow(profile, "c")
		t.expect(table.concat(profile.followers, ",")).toBe("b,c")
		ok, why, moved = PlaceLogic.follow(profile, "d")
		t.expect(`{ok}|{moved.stored}|{moved.freedSlot}`).toBe("true|b|2")
		t.expect(table.concat(profile.followers, ",")).toBe("c,d")
		-- a follower in an active huddle is skipped; every one in a huddle: "slots", nothing changes
		ok, why, moved = PlaceLogic.follow(profile, "a", nil, function(id: string): boolean
			return id == "c"
		end)
		t.expect(`{ok}|{moved.stored}`).toBe("true|d")
		t.expect(table.concat(profile.followers, ",")).toBe("c,a")
		ok, why = PlaceLogic.follow(profile, "b", nil, function(): boolean
			return true
		end)
		t.expect(`{ok}|{why}`).toBe("false|slots")
		t.expect(table.concat(profile.followers, ",")).toBe("c,a")
		-- offered in a trade, not owned
		t.expect(select(2, PlaceLogic.follow(profile, "b", { b = true }))).toBe("trade")
		t.expect(select(2, PlaceLogic.follow(profile, "ghost"))).toBe("owned")
		-- Store: out of the followers (on = false); a pet that does not follow is a no-op
		t.expect(PlaceLogic.unfollow(profile, "c")).toBe(true)
		t.expect(PlaceLogic.unfollow(profile, "c")).toBe(false)
		t.expect(table.concat(profile.followers, ",")).toBe("a")
	end)

	t.test("FOL-01-AC2 engine: PetFollow through its pipeline with 1, then 2 follow slots", function()
		-- engine services only here: the unit test above also runs offline (tools/sim/run_specs)
		local ok0, env = pcall(function()
			return {
				p = QaTarget.player(),
				qa = game:GetService("ServerStorage"):FindFirstChild("QA"),
				running = game:GetService("RunService"):IsRunning(),
			}
		end)
		if not ok0 or not env.running or not env.p or not env.qa then
			t.skip("needs Play with a player")
		end
		local p = env.p :: Player
		local qa = env.qa :: Instance
		local ServerScriptService = game:GetService("ServerScriptService")
		local QA = qa :: BindableFunction
		local Server = ServerScriptService.Server
		local Pets = require(Server.Systems.Pets) :: any
		local Sync = require(Server.Systems.Sync) :: any
		local Exhibit = require(Server.Systems.Exhibit) :: any
		local PlayerData = require(Server.Data.PlayerData) :: any
		local Guard = require(Server.Net.Guard) :: any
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
		local REMOTE = Pets.FOLLOW_REMOTE
		local function send(...: any)
			Guard.dispatch(REMOTE, p, ...)
		end
		local function followers(): string
			return table.concat(profile.followers, ",")
		end
		-- the Followers attribute every client draws: one entry per follower, keyed from its uid
		local function published(): string
			local keys = {}
			for _, e in FollowFormation.decode(p:GetAttribute("Followers")) do
				table.insert(keys, tostring(e.key))
			end
			return table.concat(keys, ",")
		end
		local function keysOf(ids: { string }): string
			local keys = {}
			for _, id in ids do
				table.insert(keys, tostring(FollowFormation.seed(id)))
			end
			return table.concat(keys, ",")
		end
		-- Pets keeps the last FOLLOW_LOG (20) refusal reasons per player. A full log (one earlier run of
		-- this test in the same Play session leaves 14, the player's own refusals add more) drops one old
		-- reason per new one at the same length, so counting from `base` read nothing ("trade,trade"
		-- came back empty on a second suite run, 2026-12-04). Uncapped while this test runs.
		local logCap = Pets.FOLLOW_LOG
		Pets.FOLLOW_LOG = math.huge
		local function newRejects(from: number): string
			local all = Pets.followRejections(p)
			local out = {}
			for i = from + 1, #all do
				table.insert(out, all[i])
			end
			return table.concat(out, ",")
		end
		local ok, err = pcall(function()
			t.expect(Pets.hasRoom(p, 4)).toBe(true)
			local function grant(rarity: string): any
				local r = Pets.grant(p, { sp = speciesOf(rarity), sz = 1, va = "normal" }, "qa")
				t.expect(r ~= nil).toBe(true)
				return r
			end
			local a, b, c, d = grant("common"), grant("rare"), grant("common"), grant("common")
			-- a known start: b alone on show, nobody following, one follow slot (QA followSlots)
			table.clear(profile.exhibit)
			profile.exhibit["1"] = b.id
			table.clear(profile.followers)
			t.expect((QA:Invoke("followSlots", p.UserId, 1) :: any).slots).toBe(1)
			Exhibit.refresh(p)
			t.expect(published()).toBe("")
			local income0 = Exhibit.incomePerSecond(p)
			t.expect(income0 > 0).toBe(true)

			-- a stored pet follows; the attribute shows it at once
			send(a.id, true)
			t.expect(followers()).toBe(a.id)
			t.expect(published()).toBe(keysOf({ a.id }))
			-- a pet on show follows: its slot stays empty, the income drops; one slot: a is stored
			send(b.id, true)
			t.expect(followers()).toBe(b.id)
			t.expect(profile.exhibit["1"]).toBe(nil)
			t.expect(Exhibit.incomePerSecond(p) < income0).toBe(true)
			t.expect(p:GetAttribute("IncomePerSec") < income0).toBe(true)
			t.expect(published()).toBe(keysOf({ b.id }))

			-- two slots: c joins; with both taken, d replaces the longest-following (b). The accepted
			-- calls are limited to 2/s with a burst of 4 (tested below): a fresh bucket for this part
			RateLimit.clear(p)
			t.expect((QA:Invoke("followSlots", p.UserId, 2) :: any).slots).toBe(2)
			send(c.id, true)
			t.expect(followers()).toBe(`{b.id},{c.id}`)
			send(d.id, true)
			t.expect(followers()).toBe(`{c.id},{d.id}`)
			t.expect(published()).toBe(keysOf({ c.id, d.id }))
			-- on = false stores the pet
			send(c.id, false)
			t.expect(followers()).toBe(d.id)
			t.expect(published()).toBe(keysOf({ d.id }))
			t.expect(profile.pets[c.id] ~= nil and profile.exhibit["1"] == nil).toBe(true)

			-- forged requests: refused with their reason, logged, nothing changes
			RateLimit.clear(p)
			local base = #Pets.followRejections(p)
			local before = followers()
			-- an unknown uid (another player's looks the same)
			send(game:GetService("HttpService"):GenerateGUID(false), true)
			send(`{p.UserId + 1}-{a.id}`, true)
			send(NAN, true)
			send(a.id, 1)
			send(a.id, true, d.id, "extra") -- rev 126: a third uid is the swap; a fourth is extra
			send(string.rep("x", 65), true)
			t.expect(newRejects(base)).toBe("owned,owned,args,args,args,args")
			Pets.setTradeLocked(p, { a.id, d.id })
			RateLimit.clear(p)
			base = #Pets.followRejections(p)
			send(a.id, true)
			send(d.id, false)
			t.expect(newRejects(base)).toBe("trade,trade")
			Pets.setTradeLocked(p, nil)
			t.expect(followers()).toBe(before)

			-- 10 requests in one second (the clock held still): Guard lets 8 through (4/s, burst 8),
			-- the handler accepts 4 (2/s, burst 4) and refuses 4 as "cooldown", Guard drops 2 as "rate"
			RateLimit.clear(p)
			base = #Pets.followRejections(p)
			local now = os.clock()
			RateLimit.setClock(function()
				return now
			end)
			for _ = 1, 10 do
				send(d.id, true) -- d already follows: each accepted call is a no-op
			end
			RateLimit.setClock(os.clock)
			Guard.flushDrops(p) -- the drop after the first is aggregated (audit A9): report it now
			RateLimit.clear(p)
			t.expect(newRejects(base)).toBe("cooldown,cooldown,cooldown,cooldown,rate,rate")
			t.expect(followers()).toBe(d.id)

			-- rev 126 (quick follow, FOL-05-AC4): PetFollow(uid, true, out) swaps the chosen follower out in
			-- one request; the new pet takes its place in the follow order, a pet on show leaves its slot
			RateLimit.clear(p)
			send(c.id, true)
			t.expect(followers()).toBe(`{d.id},{c.id}`) -- both slots taken
			send(a.id, true, c.id)
			t.expect(followers()).toBe(`{d.id},{a.id}`)
			t.expect(published()).toBe(keysOf({ d.id, a.id }))
			profile.exhibit["1"] = b.id
			Exhibit.refresh(p)
			send(b.id, true, d.id)
			t.expect(followers()).toBe(`{b.id},{a.id}`)
			t.expect(profile.exhibit["1"]).toBe(nil)
			t.expect(published()).toBe(keysOf({ b.id, a.id }))
			-- refusals change nothing: the follower left first ("swap"), the same uid, a swap with
			-- on = false and a non-string third argument ("args"), a follower offered in a trade ("trade")
			RateLimit.clear(p)
			base = #Pets.followRejections(p)
			send(c.id, true, d.id)
			send(c.id, true, c.id)
			send(c.id, false, a.id)
			send(c.id, true, 5)
			Pets.setTradeLocked(p, { a.id })
			send(c.id, true, a.id)
			Pets.setTradeLocked(p, nil)
			RateLimit.clear(p)
			t.expect(newRejects(base)).toBe("swap,args,args,args,trade")
			t.expect(followers()).toBe(`{b.id},{a.id}`)
		end)
		RateLimit.setClock(os.clock)
		Pets.setTradeLocked(p, nil)
		Pets.FOLLOW_LOG = logCap
		profile.pets = saved.pets
		table.clear(profile.exhibit)
		for k, v in saved.exhibit do
			profile.exhibit[k] = v
		end
		profile.followers = saved.followers
		profile.followSlots = saved.followSlots
		profile.album = saved.album
		profile.stats = saved.stats
		RateLimit.clear(p)
		Sync.petsFull(p)
		Sync.markDirty(p)
		Exhibit.refresh(p)
		if not ok then
			error(err, 0)
		end
	end)
end
