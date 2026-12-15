--!strict
-- FTU-01 (GAME_SPEC §9 steps 3 and 5, R40, §12; spec rev 63): the first caught pet follows the player,
-- the second goes on exhibit slot 1 and earns at the base.
-- AC3 (unit): fixture profiles through the server's catch rule as Rewards.grant runs it (the record
--   is added, PlaceLogic.followFirstCatch before stats.freed counts the catch, then Exhibit.autoFill's
--   free-slot fill that skips followers), two catches with a rejoin between (a saved copy loaded
--   through Data/Migrate.run and sanitize, then the join fill): only the fresh profile's first caught
--   pet follows, exactly once; R40 (one place per pet) after every step.
-- AC1/AC2 (unit, client rules): GuideLogic's catch chips and follower hold: the first pet's follower
--   waits for its card, chip 1 shows 4 s after the card closes, chip 2 6 s, no chip after that; the
--   chips fit every HUD frame (inside the centre column or the frame's margins; two lines at most
--   with the conservative width estimate, three on the 320 px portrait frame).
-- AC1/AC2/AC5 (engine): three instant grants through Rewards on the QA player with fresh places and
--   counters: follower then slot 1 (IncomePerSec > 0) then slot 2; the funnel logs FirstPet at the
--   first grant and SecondPet at the second, once each (the Catch.start hook), with their timings.

local QaTarget = require(script.Parent.QaTarget) :: any
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local PlaceLogic = require(Shared.Logic.PlaceLogic) :: any
local ExhibitLogic = require(Shared.Logic.ExhibitLogic) :: any
local EconomyLogic = require(Shared.Logic.EconomyLogic) :: any
local GuideLogic = require(Shared.Logic.GuideLogic) :: any
local HudLayout = require(Shared.Logic.HudLayout) :: any
local UiSizes = require(Shared.Logic.UiSizes) :: any
local PetsConfig = require(Shared.Config.Pets) :: any
local DataFolder = ServerScriptService:WaitForChild("Server"):WaitForChild("Data")
local Migrate = require(DataFolder:WaitForChild("Migrate")) :: any
local Template = require(DataFolder:WaitForChild("Template")) :: any

-- The chip texts (GAME_SPEC §9 rev 63, exact; Controllers/FtueController TEXT shows them).
local CHIP = {
	firstPet = "Nice! Your pet follows you. Catch another!",
	secondPet = "Your 2nd pet earns Coins at base over time",
	bothPets = "1st pet follows | 2nd earns Coins at base",
}

-- HUD device frames (safe frames in Play, as tests/Fol02.spec and tests/UiSizes.spec).
local DEVICES: { any } = {
	{ name = "320 px safe width (small portrait phone)", w = 320, h = 548, touch = true },
	{ name = "667x375 phone", w = 666, h = 316, touch = true },
	{ name = "Galaxy A06 800x360", w = 705, h = 280, touch = true },
	{ name = "Galaxy A16", w = 685, h = 280, touch = true },
	{ name = "iPhone 17 Pro", w = 750, h = 323, touch = true },
	{ name = "iPhone 16 Pro Max", w = 832, h = 361, touch = true },
	{ name = "Fire HD 10", w = 959, h = 541, touch = true },
	{ name = "iPad 10th gen", w = 1179, h = 761, touch = true },
	{ name = "Average Windows", w = 1365, h = 710, touch = false },
	{ name = "HD 1080", w = 1919, h = 1021, touch = false },
	{ name = "Console 1080 (Large)", w = 1919, h = 1021, touch = false, large = true },
	{ name = "portrait phone 390x750", w = 390, h = 750, touch = true },
	{ name = "narrow desktop window 560x800", w = 560, h = 800, touch = false },
}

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

local function rec(id: string, src: string?): any
	return {
		id = id,
		sp = PetsConfig.list[1].id,
		sz = 1,
		va = "normal",
		stars = 1,
		sk = 5,
		lk = false,
		bd = false,
		src = src or "thaw",
	}
end

local function fresh(): any
	local p = deepCopy(Template)
	Migrate.run(p)
	Migrate.sanitize(p)
	return p
end

-- Exhibit.autoFill: free active slots take the strongest pets not on show, followers skipped (R40).
local function fill(p: any)
	local following = PlaceLogic.followerSet(p)
	local map = ExhibitLogic.fill(p.exhibit, p.pets, EconomyLogic.slotCount(p.slotsBought, nil), function(r: any)
		return string.byte(r.id) -- any fixed order: one income per pet
	end, function(id: string): boolean
		return following[id] == true
	end)
	table.clear(p.exhibit)
	for k, v in map do
		p.exhibit[k] = v
	end
end

-- Rewards.grant's order: Pets.grant adds the record, the first-catch rule, the count, the fill.
local function catch(p: any, id: string)
	p.pets[id] = rec(id)
	PlaceLogic.followFirstCatch(p, id)
	p.stats.freed += 1
	fill(p)
end

-- A rejoin: the saved copy through the load path (Migrate.run, sanitize), then the join fill.
local function rejoin(p: any): any
	local data = deepCopy(p)
	Migrate.run(data)
	Migrate.sanitize(data)
	fill(data)
	return data
end

-- R40: every pet in at most one place; followers owned, once each, within followSlots.
local function onePlace(p: any): string?
	local shown: { [string]: boolean } = {}
	for slot, id in p.exhibit do
		if type(p.pets[id]) ~= "table" then
			return `exhibit[{slot}] {id} not owned`
		elseif shown[id] then
			return `{id} on show twice`
		end
		shown[id] = true
	end
	local seen: { [string]: boolean } = {}
	for _, id in p.followers do
		if type(p.pets[id]) ~= "table" then
			return `follower {id} not owned`
		elseif shown[id] then
			return `{id} follows and is on show`
		elseif seen[id] then
			return `{id} follows twice`
		end
		seen[id] = true
	end
	if #p.followers > PlaceLogic.slots(p.followSlots) then
		return "more followers than slots"
	end
	return nil
end

local function shown(p: any): string
	local keys = {}
	for k, id in p.exhibit do
		table.insert(keys, `{k}={id}`)
	end
	table.sort(keys)
	return table.concat(keys, ",")
end

local function state(p: any): string
	return `followers {table.concat(p.followers, ",")} | show {shown(p)} | freed {p.stats.freed}`
end

return function(t: any)
	-- AC3 ---------------------------------------------------------------------------------------
	t.test("FTU-01-AC3 only a fresh profile's first caught pet follows, once, a rejoin between", function()
		local fixtures: { { name: string, make: () -> any, want: { string } } } = {
			{
				name = "fresh",
				make = fresh,
				want = {
					"followers c1 | show  | freed 1",
					"followers c1 | show  | freed 1", -- the rejoin keeps it following, nothing on show
					"followers c1 | show 1=c2 | freed 2",
				},
			},
			{
				name = "fresh, a follower already set",
				make = function()
					local p = fresh()
					p.pets.s = rec("s", "trade")
					p.followers = { "s" }
					return p
				end,
				want = {
					"followers s | show 1=c1 | freed 1",
					"followers s | show 1=c1 | freed 1",
					"followers s | show 1=c1,2=c2 | freed 2",
				},
			},
			{
				name = "existing, freed 2, no follower",
				make = function()
					local p = fresh()
					p.pets.a = rec("a")
					p.pets.b = rec("b")
					p.exhibit["1"] = "a"
					p.exhibit["2"] = "b"
					p.stats.freed = 2
					return p
				end,
				want = {
					"followers  | show 1=a,2=b,3=c1 | freed 3",
					"followers  | show 1=a,2=b,3=c1 | freed 3",
					"followers  | show 1=a,2=b,3=c1,4=c2 | freed 4",
				},
			},
			{
				name = "fresh, first pet from a non-catch source (a trade; the Starter Pack was one before rev 128)",
				make = function()
					local p = fresh()
					p.pets.s = rec("s", "trade")
					fill(p) -- a received pet goes through the fill like any other
					return p
				end,
				want = {
					"followers  | show 1=s,2=c1 | freed 1",
					"followers  | show 1=s,2=c1 | freed 1",
					"followers  | show 1=s,2=c1,3=c2 | freed 2",
				},
			},
		}
		for _, f in fixtures do
			local p = f.make()
			t.expect(`{f.name}: {onePlace(p)}`).toBe(`{f.name}: nil`)
			catch(p, "c1")
			t.expect(`{f.name} catch 1: {state(p)}`).toBe(`{f.name} catch 1: {f.want[1]}`)
			t.expect(`{f.name}: {onePlace(p)}`).toBe(`{f.name}: nil`)
			p = rejoin(p)
			t.expect(`{f.name} rejoin: {state(p)}`).toBe(`{f.name} rejoin: {f.want[2]}`)
			t.expect(`{f.name}: {onePlace(p)}`).toBe(`{f.name}: nil`)
			catch(p, "c2")
			t.expect(`{f.name} catch 2: {state(p)}`).toBe(`{f.name} catch 2: {f.want[3]}`)
			t.expect(`{f.name}: {onePlace(p)}`).toBe(`{f.name}: nil`)
		end
	end)

	t.test("FTU-01-AC3 the first-pet follow never repeats: stored, released or after a rejoin", function()
		-- the first pet stored before the rejoin: the next catch goes on show, nobody follows
		local p = fresh()
		catch(p, "c1")
		PlaceLogic.store(p, "c1")
		p = rejoin(p)
		t.expect(state(p)).toBe("followers  | show 1=c1 | freed 1") -- the join fill puts it on show
		catch(p, "c2")
		t.expect(state(p)).toBe("followers  | show 1=c1,2=c2 | freed 2")
		t.expect(onePlace(p)).toBe(nil)
		-- the first pet released: the profile has no pets again, but freed is 1, so no second follow
		local q = fresh()
		catch(q, "c1")
		PlaceLogic.removePet(q, "c1")
		q.pets.c1 = nil
		q = rejoin(q)
		catch(q, "c2")
		t.expect(state(q)).toBe("followers  | show 1=c2 | freed 2")
		-- a granted pet the rule refuses: unknown id, or a malformed profile
		local r = fresh()
		t.expect(PlaceLogic.followFirstCatch(r, "missing")).toBe(false)
		t.expect(PlaceLogic.followFirstCatch({ pets = {}, followers = {} }, "x")).toBe(false)
		r.pets.c1 = rec("c1")
		r.stats.freed = 0 / 0
		t.expect(PlaceLogic.followFirstCatch(r, "c1")).toBe(false)
		t.expect(#r.followers).toBe(0)
	end)

	-- AC1 / AC2 (client rules) -------------------------------------------------------------------
	t.test("FTU-01-AC1/AC2 catch chips: after the card, 4 s then 6 s, none after the second", function()
		t.expect(`{GuideLogic.PRAISE.firstPet}|{GuideLogic.PRAISE.secondPet}`).toBe("4|6")
		-- first catch: the chase holds the follower; the catch's chip waits for its card
		t.expect(GuideLogic.holdFollower(0, 0, nil)).toBe(true) -- chasing
		t.expect(GuideLogic.holdFollower(0, GuideLogic.HOLD_GRACE + 0.1, nil)).toBe(false) -- chase lost
		local p = GuideLogic.praiseFor(0, 100)
		t.expect(p ~= nil and p.key).toBe("firstPet")
		t.expect(GuideLogic.holdFollower(1, 5, p)).toBe(true) -- the card is up: still held
		local key
		p, key = GuideLogic.stepPraise(p, 103, true) -- card open 3 s
		t.expect(`{p ~= nil}|{key}`).toBe("true|nil")
		p, key = GuideLogic.stepPraise(p, 105, false) -- card closed at 105: chip shows, hold ends
		t.expect(`{p ~= nil}|{key}`).toBe("true|firstPet")
		t.expect(GuideLogic.holdFollower(1, 6, p)).toBe(false)
		p, key = GuideLogic.stepPraise(p, 108.9, true) -- once shown, a new card does not hide it
		t.expect(key).toBe("firstPet")
		p, key = GuideLogic.stepPraise(p, 109, false) -- 4 s later: over, the guidance comes back
		t.expect(`{p}|{key}`).toBe("nil|nil")
		-- second catch: 6 s after its card
		p = GuideLogic.praiseFor(1, 200)
		t.expect(p ~= nil and p.key).toBe("secondPet")
		t.expect(GuideLogic.holdFollower(2, 0, p)).toBe(false) -- only the first pet is held
		p, key = GuideLogic.stepPraise(p, 202, false)
		t.expect(key).toBe("secondPet")
		p, key = GuideLogic.stepPraise(p, 207.9, false)
		t.expect(key).toBe("secondPet")
		p, key = GuideLogic.stepPraise(p, 208, false)
		t.expect(`{p}|{key}`).toBe("nil|nil")
		-- later catches: no chip
		t.expect(GuideLogic.praiseFor(2, 300)).toBe(nil)
		t.expect(GuideLogic.praiseFor(7, 300)).toBe(nil)
		-- a chase that never ends with the screen otherwise clear
		p = GuideLogic.praiseFor(0, 400)
		p, key = GuideLogic.stepPraise(p, 400 + GuideLogic.PRAISE_WAIT - 0.1, true)
		t.expect(key).toBe(nil)
		p, key = GuideLogic.stepPraise(p, 400 + GuideLogic.PRAISE_WAIT, true)
		t.expect(key).toBe("firstPet")
		t.expect(GuideLogic.holdFollower(1, 99, p)).toBe(false)
	end)

	t.test("FTU-01 a quick next thaw hides guidance and preserves six visible seconds of income help", function()
		for before = 0, 1 do
			local p, key = GuideLogic.stepPraise(GuideLogic.praiseFor(before, 0), 1, false)
			assert(p and key, "expected a visible catch chip")
			local deadline = 1 + GuideLogic.PRAISE[key]
			local held, hidden = GuideLogic.stepPraise(p, 2, false, true)
			t.expect(hidden).toBe(nil)
			t.expect(GuideLogic.holdFollower(before + 1, 10, held)).toBe(false)
			local resumed, visible = GuideLogic.stepPraise(held, 3, false, false)
			t.expect(visible).toBe(key)
			if before == 1 then
				local paused, pausedKey = GuideLogic.stepPraise(resumed, deadline, true)
				t.expect(pausedKey).toBe(nil)
				local again, resumedKey = GuideLogic.stepPraise(paused, deadline + 20, false)
				t.expect(resumedKey).toBe("secondPet")
				resumed = again
				deadline += 21
			end
			local ended = GuideLogic.stepPraise(resumed, deadline, false, false)
			t.expect(ended).toBe(nil)
		end
	end)

	-- Codex audit B5: in an instant-release crack (Core Ice, QA blocks) there is no chase, and the
	-- Followers attribute arrives with the grant, before BlockCracked queues the card's chip, so the
	-- first follower was drawn under the card. The hold is on from before the first catch.
	t.test(
		"audit B5 instant release: the first follower is held from before the catch until its card closes",
		function()
			local never = math.huge -- no chase ever ran
			-- a fresh profile (nothing caught, nothing follows), no chase: held before the catch
			t.expect(GuideLogic.holdFollower(0, never, nil, true)).toBe(true)
			-- the catch arrives (BlockCracked): caught 1, the first chip waits for the card: still held
			local p = GuideLogic.praiseFor(0, 50)
			t.expect(GuideLogic.holdFollower(1, never, p, true)).toBe(true)
			-- the throttled state catches up (freed 1, one follower): the card still holds it
			t.expect(GuideLogic.holdFollower(1, never, p, false)).toBe(true)
			local key
			p, key = GuideLogic.stepPraise(p, 52, true) -- card open
			t.expect(key).toBe(nil)
			t.expect(GuideLogic.holdFollower(1, never, p, false)).toBe(true)
			p, key = GuideLogic.stepPraise(p, 53, false) -- card closed: the chip shows, the follower appears
			t.expect(key).toBe("firstPet")
			t.expect(GuideLogic.holdFollower(1, never, p, false)).toBe(false)
			-- not fresh (a received pet follows before any catch): never held without a chase or a card
			t.expect(GuideLogic.holdFollower(0, never, nil, false)).toBe(false)
			-- a returning player: nothing to hold
			t.expect(GuideLogic.holdFollower(3, never, nil, false)).toBe(false)
			t.expect(GuideLogic.holdFollower(3, never, nil, true)).toBe(false)
		end
	)

	-- Codex audit 2026-12-04 #2: the throttled StateSync (freed 1) could reach the client before the
	-- first BlockCracked, which then counted the same pet again: the second-pet chip after one catch.
	t.test("audit #2 the catch count is the same in both delivery orders and counts each pet once", function()
		local function chipAfter(c: any, freed: number, id: string, n: number?): string?
			local before = GuideLogic.countCatch(c, freed, id, n)
			local p = if before ~= nil then GuideLogic.praiseFor(before, 0) else nil
			return if p then p.key else nil
		end
		-- reveal first, then the sync
		local a = GuideLogic.newCount()
		t.expect(GuideLogic.syncCount(a, 0)).toBe(0)
		t.expect(chipAfter(a, 0, "pet-1", 1)).toBe("firstPet")
		t.expect(GuideLogic.syncCount(a, 1)).toBe(1)
		-- the sync first (freed already 1), then the reveal of the same pet: still the first pet
		local b = GuideLogic.newCount()
		t.expect(GuideLogic.syncCount(b, 0)).toBe(0)
		t.expect(GuideLogic.syncCount(b, 1)).toBe(1)
		t.expect(chipAfter(b, 1, "pet-1", 1)).toBe("firstPet")
		t.expect(b.caught).toBe(1)
		t.expect(GuideLogic.holdFollower(b.caught, math.huge, GuideLogic.praiseFor(0, 0), false)).toBe(true)
		-- the same pet's reveal again: counted once
		t.expect(GuideLogic.countCatch(b, 1, "pet-1", 1)).toBe(nil)
		t.expect(b.caught).toBe(1)
		-- the second pet, sync first again: the second chip, the guidance ends at two
		t.expect(GuideLogic.syncCount(b, 2)).toBe(2)
		t.expect(chipAfter(b, 2, "pet-2", 2)).toBe("secondPet")
		t.expect(b.caught).toBe(2)
		-- a third catch gets no chip in either order
		t.expect(chipAfter(b, 2, "pet-3", 3)).toBe(nil)
		t.expect(b.caught).toBe(3)
		for i = 4, 10000 do
			GuideLogic.countCatch(b, i, `pet-{i}`, i)
		end
		local kept = 0
		for _ in b.seen do
			kept += 1
		end
		t.expect(kept).toBe(2)
		t.expect(b.caught).toBe(10000)
		-- a reset profile (Studio QA freshJoin) starts over and forgets the old ids
		t.expect(chipAfter(b, 0, "pet-1", 1)).toBe("firstPet")
		-- no ordinal (an older server): the local count + 1, still once per pet id
		local c = GuideLogic.newCount()
		t.expect(chipAfter(c, 0, "pet-9", nil)).toBe("firstPet")
		t.expect(GuideLogic.countCatch(c, 0, "pet-9", nil)).toBe(nil)
		t.expect(c.caught).toBe(1)
	end)

	t.test("FTU-01-AC1/AC2 overlapping reveals explain both placements once, then release the menu tour", function()
		local first = GuideLogic.praiseFor(0, 1)
		local pair = GuideLogic.praiseFor(1, 2, first)
		local waiting, hidden = GuideLogic.stepPraise(pair, 4, true)
		t.expect(hidden).toBe(nil)
		t.expect(GuideLogic.holdFollower(2, 4, waiting)).toBe(true)
		t.expect(GuideLogic.holdFollower(2, 4, waiting, false, 1 + GuideLogic.PRAISE_WAIT)).toBe(false)
		local visible, key = GuideLogic.stepPraise(waiting, 5, false)
		t.expect(key).toBe("bothPets")
		t.expect(GuideLogic.holdFollower(2, 5, visible)).toBe(false)
		local paused, empty = GuideLogic.stepPraise(visible, 6, false, true)
		t.expect(empty).toBe(nil)
		local resumed, again = GuideLogic.stepPraise(paused, 16, false)
		t.expect(again).toBe("bothPets")
		local done = GuideLogic.stepPraise(resumed, 21, false)
		t.expect(done).toBe(nil)
		local seen = GuideLogic.stepPraise(first, 3, false)
		local separate = GuideLogic.praiseFor(1, 4, seen)
		local _, normal = GuideLogic.stepPraise(separate, 5, false)
		t.expect(normal).toBe("secondPet")
	end)

	t.test("FTU-01 a late second grant never renews the first hold or consumes a hidden first prompt", function()
		for _, at in { 19, 21, 35 } do
			local pending, hidden = GuideLogic.stepPraise(GuideLogic.praiseFor(0, 0), at, true, true)
			t.expect(hidden).toBe(nil)
			local both = GuideLogic.praiseFor(1, at, pending)
			t.expect(GuideLogic.holdFollower(2, 99, both, false, math.max(at, 20))).toBe(false)
			local _, key = GuideLogic.stepPraise(both, at + 5, false, false)
			t.expect(key).toBe("bothPets")
		end
	end)

	t.test("FTU-01 a queued reveal still owns the screen after the first follower timeout", function()
		local prompt = GuideLogic.praiseFor(0, 0)
		for _, now in { 1, 24, 25, 26 } do
			local held, key = GuideLogic.stepPraise(prompt, now, false, true)
			t.expect(key).toBe(nil)
			t.expect(GuideLogic.holdFollower(1, 99, held, false, now)).toBe(now < GuideLogic.PRAISE_WAIT)
			prompt = held
		end
		local _, first = GuideLogic.stepPraise(prompt, 27, false, false)
		t.expect(first).toBe("firstPet")
	end)

	t.test("FTU-01-AC1/AC2 the catch chips fit every HUD frame: two lines at most, clear of the rail", function()
		local size = UiSizes.TEXT.regular.hud
		local PAD = 16 -- the chip's UIPadding left and right (FtueController)
		for _, dev in DEVICES do
			local scale = HudLayout.scaleFor(dev.w, dev.h, dev.touch, dev.large == true)
			local l = HudLayout.compute({ w = dev.w, h = dev.h, scale = scale, touch = dev.touch })
			local maxW = GuideLogic.chipWidth(l.w, l.centreMinLeft, l.centreMaxRight, UiSizes.MARGIN)
			t.expect(`{dev.name}: width {maxW >= 240}`).toBe(`{dev.name}: width true`)
			t.expect(`{dev.name}: inside {maxW <= l.w - 2 * UiSizes.MARGIN}`).toBe(`{dev.name}: inside true`)
			local symmetric = math.min(2 * (l.w / 2 - l.centreMinLeft), 2 * (l.centreMaxRight - l.w / 2))
			if symmetric >= 240 then
				-- centred: clear of the rail and the player list
				t.expect(`{dev.name}: clear {l.w / 2 - maxW / 2 >= l.centreMinLeft - 0.01}`)
					.toBe(`{dev.name}: clear true`)
			end
			for key, text in CHIP do
				-- UiSizes.estimate wraps earlier than the real font (0.6 em against 0.38-0.45 measured):
				-- two lines at most, three on the 320 px portrait frame (two with the measured em)
				local h = UiSizes.estimate(text, size, maxW - 2 * PAD - UiSizes.WRAP_SLACK, true)
				local lines = if maxW >= 360 then 2 else 3
				t.expect(`{dev.name} {key}: {h <= lines * size}`).toBe(`{dev.name} {key}: true`)
			end
		end
		-- minimal text: one short sentence each, no explainer
		t.expect(#CHIP.firstPet <= 44 and #CHIP.secondPet <= 44).toBe(true)
	end)

	-- AC1 / AC2 / AC5 (engine) -------------------------------------------------------------------
	t.test("FTU-01-AC1/AC2/AC5 engine: three grants on fresh places: follower, slot 1, slot 2, funnel", function()
		-- engine services only here: the tests above also run offline (tools/sim/run_specs)
		local ok0, env = pcall(function()
			return {
				p = QaTarget.player(),
				running = game:GetService("RunService"):IsRunning(),
				studio = game:GetService("RunService"):IsStudio(),
			}
		end)
		if not ok0 or not env.running or not env.studio or not env.p then
			t.skip("needs Play in Studio with a player")
		end
		local p = env.p :: Player
		local Server = ServerScriptService.Server
		local Rewards = require(Server.Systems.Rewards) :: any
		local Exhibit = require(Server.Systems.Exhibit) :: any
		local Sync = require(Server.Systems.Sync) :: any
		local PlayerData = require(Server.Data.PlayerData) :: any
		local Analytics = require(Server.Analytics) :: any
		local IceLogic = require(Shared.Logic.IceLogic) :: any
		local prof = PlayerData.get(p)
		t.expect(`profile {prof ~= nil}`).toBe("profile true")
		PlayerData.markQA(p)
		local backup = deepCopy(prof)
		local attrs: { [string]: any } = {}
		for _, name in { "FtueT_FirstPet", "FtueT_SecondPet" } do
			attrs[name] = p:GetAttribute(name)
		end
		local steps: { string } = {}
		Analytics.setBackend({
			onboarding = function(_player, i, name)
				table.insert(steps, `{i}{name}`)
				return true
			end,
			economy = function() end,
			custom = function() end,
		})
		local function grant(): string
			local sp = PetsConfig.byId.birch_fawn or PetsConfig.list[1]
			local prize = Rewards.create(p, IceLogic.fixed(sp.id, os.time()), "thaw")
			local ok, why, out = Rewards.release(prize)
			t.expect(`{ok}|{why}`).toBe("true|nil")
			-- audit #2: the reveal carries the catch's ordinal, the profile's freed count after it
			t.expect(`n {Rewards.reveal(out).n}`).toBe(`n {prof.stats.freed}`)
			t.expect(Rewards.reveal(out).chased).toBe(nil)
			t.expect(Rewards.reveal(out, true).chased).toBe(true)
			t.expect(Rewards.reveal(nil, true).chased).toBe(nil)
			task.wait() -- the granted hooks run in their own threads
			return out.record.id
		end
		local ok, err = pcall(function()
			-- fresh places and counters (the funnel past TraceCompleted, as after a first trace)
			prof.pets = {}
			table.clear(prof.exhibit)
			prof.followers = {}
			prof.followSlots = 1
			prof.slotsBought = 0
			prof.stats.freed = 0
			prof.ftue.step = 4
			prof.ftue.firstPetAt = 0
			Exhibit.refresh(p)
			-- AC1: the first catch follows, the exhibit stays empty, the follower is published
			local a = grant()
			t.expect(state(prof)).toBe(`followers {a} | show  | freed 1`)
			t.expect(onePlace(prof)).toBe(nil)
			-- the follower is published, so clients draw it (Exhibit.refresh after the grant)
			local followers = p:GetAttribute("Followers")
			t.expect(`Followers published {type(followers) == "string" and followers ~= ""}`)
				.toBe("Followers published true")
			t.expect(`IncomePerSec {p:GetAttribute("IncomePerSec")}`).toBe("IncomePerSec 0")
			t.expect(table.concat(steps, ",")).toBe("5FirstPet")
			t.expect(`FtueT_FirstPet {type(p:GetAttribute("FtueT_FirstPet"))}`).toBe("FtueT_FirstPet number")
			t.expect((Sync.snapshot(p) :: any).followers[1]).toBe(a)
			-- AC2: the second goes on slot 1 and income starts; the follower stays
			local b = grant()
			t.expect(state(prof)).toBe(`followers {a} | show 1={b} | freed 2`)
			t.expect(onePlace(prof)).toBe(nil)
			local ips = p:GetAttribute("IncomePerSec")
			t.expect(`income starts {type(ips) == "number" and ips > 0}`).toBe("income starts true")
			t.expect(table.concat(steps, ",")).toBe("5FirstPet,6SecondPet")
			-- later catches fill free slots and none follows; each funnel step logged once
			local c = grant()
			t.expect(state(prof)).toBe(`followers {a} | show 1={b},2={c} | freed 3`)
			t.expect(onePlace(prof)).toBe(nil)
			t.expect(table.concat(steps, ",")).toBe("5FirstPet,6SecondPet")
		end)
		Analytics.setBackend(nil)
		for k in prof do
			if backup[k] == nil then
				prof[k] = nil
			end
		end
		for k, v in backup do
			if k == "exhibit" then
				table.clear(prof.exhibit)
				for slot, id in v do
					prof.exhibit[slot] = id
				end
			else
				prof[k] = deepCopy(v)
			end
		end
		-- A missing starting attribute is absent from attrs. Explicitly clear it.
		for _, name in { "FtueT_FirstPet", "FtueT_SecondPet" } do
			p:SetAttribute(name, attrs[name])
		end
		Exhibit.refresh(p)
		Sync.petsFull(p)
		Sync.markDirty(p)
		if not ok then
			error(err, 0)
		end
	end)
end
