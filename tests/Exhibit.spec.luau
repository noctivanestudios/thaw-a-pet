--!strict
-- EXH-01: bases, exhibit slots and the income collector (GAME_SPEC §4 Exhibit, R7, R8).
-- Unit (pure Shared/Logic/ExhibitLogic): AC1 base assignment and reassignment for 10 joining players;
-- AC2 income math (1 + 2 + 4 Coins/s for 60 s = 420 +-7, by measured time, also when ticks wake
-- late), the 60-min cap, the live counter; remote validation (argument specs, place / remove checks:
-- forged and foreign uids, NaN / inf / fractional / out-of-range slots, locked slots, trades); auto
-- fill and Best pets; the drawing model (locked pedestal plan with prices, descriptors and the
-- replicated string, pedestal size fit, idle motion, income text).
-- Engine (Play with a player, through QA runTests): AC1 base and attributes on the live player,
-- every player's own base and, through the join journal (Codex audit B11), real leaves, joins and a
-- rejoin in one session (AC1 reassignment, AC3 the "While you were away" attributes after 10 min);
-- AC2 accrual and collect through Systems/Exhibit, and the ExhibitAction handler refusing bad
-- requests with nothing changed; the profile is restored afterwards.

local QaTarget = require(script.Parent.QaTarget) :: any
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ExhibitLogic = require(Shared.Logic.ExhibitLogic) :: any
local ClaimLayout = require(Shared.HubLayout) :: any -- CLAIM_ORDER (rev 112)
local Economy = require(Shared.Config.Economy) :: any
local UiText = require(Shared.Config.UiText) :: any

local NAN = 0 / 0

local function close(a: number?, b: number, eps: number?): boolean
	return type(a) == "number" and math.abs(a - b) <= (eps or 1e-9)
end

-- Plain records whose income is their `v` field (the logic takes the income function).
local function incomeOf(rec: any): number
	return rec.v
end

local function pets(list: { [string]: number }): { [string]: any }
	local out = {}
	for id, v in list do
		out[id] = { v = v }
	end
	return out
end

local function count(map: { [any]: any }): number
	local n = 0
	for _ in map do
		n += 1
	end
	return n
end

-- Join journal (Codex audit B11): EXH-01-AC1 and AC3 with real joins, leaves and a rejoin in one
-- Play session (Studio Test > Clients and Servers). The first engine run arms it on the server; it
-- lives in this module's state, which stays for the session (QA runTests requires the spec once). The
-- tester then closes a client, waits, starts one again (the same test player comes back as a rejoin)
-- and runs the tests again. A join records the base it got and the lowest base free at that moment; a
-- leave records its base and, 0.5 s later, whether the base was cleared; a rejoin records how long
-- the player was away and the "While you were away" attributes it got. A player marked for QA (the
-- other engine tests) drops its QA changes on leave, so the rejoin check uses players without a QA
-- backup.
type Journal = {
	armed: boolean,
	entries: { any },
	lastIndex: { [number]: number },
	lastStored: { [number]: number },
	conns: { RBXScriptConnection },
}
local journal: Journal = { armed = false, entries = {}, lastIndex = {}, lastStored = {}, conns = {} }

local function baseModelOf(index: number): Instance?
	local world = game:GetService("Workspace"):FindFirstChild("World")
	local hub = world and world:FindFirstChild("Hub")
	local bases = hub and hub:FindFirstChild("Bases")
	return bases and bases:FindFirstChild(`Base{index}`)
end

-- The first base in claim order nobody but `player` holds: the base a joiner must get
-- (ExhibitLogic.claimBase; rev 112: HubLayout.CLAIM_ORDER, nearest the zone 1 gate first).
local function lowestFreeFor(Exhibit: any, player: Player, bases: number): number?
	for _, i in ClaimLayout.CLAIM_ORDER do
		if i > bases then
			continue
		end
		local owner = Exhibit.baseOwner(i)
		if owner == nil or owner == player then
			return i
		end
	end
	return nil
end

local function watchPlayer(Exhibit: any, bases: number, player: Player, join: any?)
	local uid = player.UserId
	local function onIndex()
		local index = player:GetAttribute("BaseIndex")
		if type(index) ~= "number" then
			return
		end
		journal.lastIndex[uid] = index
		if join and join.index == nil then
			join.index = index
			join.lowestFree = lowestFreeFor(Exhibit, player, bases)
		end
	end
	local function onStored()
		local v = player:GetAttribute("CollectorStored")
		if type(v) == "number" then
			journal.lastStored[uid] = v
		end
	end
	local function onAway()
		if join and type(player:GetAttribute("AwayAt")) == "number" then
			join.away = {
				seconds = player:GetAttribute("AwaySeconds"),
				stored = player:GetAttribute("AwayStored"),
				cap = player:GetAttribute("AwayCap"),
			}
		end
	end
	table.insert(journal.conns, player:GetAttributeChangedSignal("BaseIndex"):Connect(onIndex))
	table.insert(journal.conns, player:GetAttributeChangedSignal("CollectorStored"):Connect(onStored))
	table.insert(journal.conns, player:GetAttributeChangedSignal("AwayAt"):Connect(onAway))
	onIndex()
	onStored()
end

local function armJournal(Exhibit: any, PlayerData: any, bases: number)
	if journal.armed then
		return
	end
	journal.armed = true
	for _, player in Players:GetPlayers() do
		watchPlayer(Exhibit, bases, player, nil)
	end
	table.insert(
		journal.conns,
		Players.PlayerAdded:Connect(function(player: Player)
			local join: any = { kind = "join", userId = player.UserId, name = player.Name, at = os.time() }
			for i = #journal.entries, 1, -1 do
				local e = journal.entries[i]
				if e.kind == "leave" and e.userId == player.UserId then
					join.rejoinOf = i
					join.awayFor = join.at - e.at
					break
				end
			end
			table.insert(journal.entries, join)
			watchPlayer(Exhibit, bases, player, join)
		end)
	)
	table.insert(
		journal.conns,
		Players.PlayerRemoving:Connect(function(player: Player)
			local uid = player.UserId
			local profile = PlayerData.get(player)
			local leave: any = {
				kind = "leave",
				userId = uid,
				name = player.Name,
				at = os.time(),
				index = journal.lastIndex[uid],
				lastStored = journal.lastStored[uid],
				qa = profile ~= nil and profile._qaBackup ~= nil,
			}
			table.insert(journal.entries, leave)
			task.delay(0.5, function()
				local index = leave.index
				if type(index) ~= "number" then
					return
				end
				local owner = Exhibit.baseOwner(index)
				local m = baseModelOf(index)
				local ownerId = m and m:GetAttribute("OwnerId")
				-- cleared, or already taken by a new joiner (then that joiner's id is on the base)
				leave.cleared = owner ~= player
					and (ownerId == nil or (owner ~= nil and ownerId == owner.UserId and owner.Parent == Players))
			end)
		end)
	)
end

return function(t: any)
	-- AC1 ---------------------------------------------------------------------------------------------

	t.test(
		"EXH-01-AC1 10 players joining at once get 10 different bases; a freed base goes to the next joiner",
		function()
			local owners: { [number]: any } = {}
			local seen: { [number]: boolean } = {}
			for i = 1, 10 do
				local base = ExhibitLogic.claimBase(owners, `p{i}`, 10)
				t.expect(type(base)).toBe("number")
				t.expect(seen[base]).toBe(nil)
				seen[base] = true
			end
			t.expect(count(seen)).toBe(10)
			-- an 11th player finds no base; asking again for a held base returns the same one
			t.expect(ExhibitLogic.claimBase(owners, "p11", 10)).toBe(nil)
			t.expect(ExhibitLogic.claimBase(owners, "p3", 10)).toBe(3)
			-- p4 leaves: its base is cleared and the next joiner gets it
			t.expect(ExhibitLogic.freeBase(owners, "p4")).toBe(4)
			t.expect(owners[4]).toBe(nil)
			t.expect(ExhibitLogic.freeBase(owners, "p4")).toBe(nil)
			t.expect(ExhibitLogic.claimBase(owners, "p12", 10)).toBe(4)
			-- two leave, two join: the lowest free base first
			ExhibitLogic.freeBase(owners, "p9")
			ExhibitLogic.freeBase(owners, "p2")
			t.expect(ExhibitLogic.claimBase(owners, "p13", 10)).toBe(2)
			t.expect(ExhibitLogic.claimBase(owners, "p14", 10)).toBe(9)
			t.expect(count(owners)).toBe(10)
		end
	)

	-- AC2 ---------------------------------------------------------------------------------------------

	t.test("EXH-01-AC2 pets earning 1 + 2 + 4 for 60 s fill the collector with 420 +-7", function()
		local ips = 1 + 2 + 4
		local stored = 0
		for _ = 1, 60 do
			stored = ExhibitLogic.accrue(stored, ips, 1)
		end
		t.expect(close(stored, 420)).toBe(true)
		-- late wake-ups (task.wait(1) returns after 1.0..1.08 s): the time is measured, so 60 s of
		-- real time still pays 420; counting ticks would pay 7 per tick and fall short
		local clock, last, ticks = 0, 0, 0
		stored = 0
		local lateBy = { 0.03, 0.01, 0.08, 0.0, 0.05 }
		while true do
			local nextAt = clock + 1 + lateBy[(ticks % #lateBy) + 1]
			if nextAt > 60 then
				break
			end
			clock = nextAt
			ticks += 1
			stored = ExhibitLogic.accrue(stored, ips, clock - last)
			last = clock
		end
		t.expect(ticks < 60).toBe(true) -- fewer ticks than seconds ...
		t.expect(math.abs(ticks * ips - 420) > 7).toBe(true) -- ... so a per-tick +7 misses AC2
		stored = ExhibitLogic.accrue(stored, ips, 60 - last) -- the touch at 60 s: the time since the last tick
		t.expect(math.abs(stored - 420) <= 7).toBe(true)
		t.expect(close(stored, 420, 1e-6)).toBe(true)
		-- collecting pays the whole Coins; the rest (under 1) shows as 0
		local paid = math.floor(stored)
		t.expect(math.abs(paid - 420) <= 7).toBe(true)
		t.expect(math.floor(stored - paid)).toBe(0)
	end)

	t.test("EXH-01-AC2 the collector stops at 60 min of income and never drops a larger store", function()
		t.expect(Economy.COLLECTOR_CAP_SECONDS).toBe(3600)
		t.expect(ExhibitLogic.cap(7)).toBe(25200)
		local stored = 0
		for _ = 1, 8000 do
			stored = ExhibitLogic.accrue(stored, 7, 1)
		end
		t.expect(stored).toBe(25200)
		-- income fell to 1/s (pets taken off): the 25,200 stay, nothing more is added
		t.expect(ExhibitLogic.accrue(25200, 1, 1)).toBe(25200)
		-- a stalled server pays at most MAX_STEP seconds at once
		t.expect(ExhibitLogic.accrue(0, 7, 3600)).toBe(7 * ExhibitLogic.MAX_STEP)
		-- bad numbers change nothing
		for _, bad in { NAN, math.huge, -math.huge, -1, 0 } :: { number } do
			t.expect(ExhibitLogic.accrue(10, bad, 1)).toBe(10)
			t.expect(ExhibitLogic.accrue(10, 7, bad)).toBe(10)
		end
		t.expect(ExhibitLogic.accrue(NAN, 7, 1)).toBe(7)
		t.expect(ExhibitLogic.cap(NAN)).toBe(0)
	end)

	t.test("EXH-01 preserves overflow and fractional Coins at the wallet limit", function()
		local max = Economy.MAX_COINS
		local paid = ExhibitLogic.collectible(19.75, max - 5)
		t.expect(paid).toBe(5)
		t.expect(ExhibitLogic.collectible(19.75 - paid, max)).toBe(0)
		t.expect(ExhibitLogic.collectible(19.75 - paid, 0)).toBe(14)
		for _, old in { 2 ^ 53, 1e17, 1e18, 1e30 } do
			t.expect(ExhibitLogic.collectible(old, max - 1)).toBe(0)
			for _, room in { 2, 31, 101, 10000, max } do
				local amount = ExhibitLogic.collectible(old, max - room)
				t.expect(amount >= 0 and amount <= room).toBe(true)
				t.expect(old - (old - amount)).toBe(amount)
			end
		end
		t.expect(ExhibitLogic.collectible(1e17, max - 31)).toBe(16)
		t.expect(ExhibitLogic.cap(max, 3600)).toBe(max)
		t.expect(ExhibitLogic.accrue(max - 1, max, 4)).toBe(max)
		t.expect(ExhibitLogic.shownStored(max - 1, max, 1, max * 2)).toBe(max)
		for _, bad in { NAN, math.huge, -math.huge, -1 } :: { number } do
			t.expect(ExhibitLogic.collectible(10, bad)).toBe(0)
			t.expect(ExhibitLogic.collectible(bad, 0)).toBe(0)
		end
	end)

	t.test("the collector board counts on between server updates, at most 1.5 s and never past the cap", function()
		t.expect(ExhibitLogic.shownStored(100, 7, 0)).toBe(100)
		t.expect(close(ExhibitLogic.shownStored(100, 7, 0.5), 103.5)).toBe(true)
		t.expect(close(ExhibitLogic.shownStored(100, 7, 9), 110.5)).toBe(true)
		t.expect(ExhibitLogic.shownStored(25199, 7, 1)).toBe(25200)
		t.expect(ExhibitLogic.shownStored(30000, 7, 1)).toBe(30000)
		t.expect(ExhibitLogic.shownStored(100, NAN, 1)).toBe(100)
	end)

	t.test("COLLECT works at the base only: within 14 studs of the pad, 10 up or down", function()
		local pad = Vector3.new(100, 1, -20)
		t.expect(ExhibitLogic.atCollector(pad + Vector3.new(0, 3, 0), pad)).toBe(true)
		t.expect(ExhibitLogic.atCollector(pad + Vector3.new(13.9, 3, 0), pad)).toBe(true)
		t.expect(ExhibitLogic.atCollector(pad + Vector3.new(10, 3, 10), pad)).toBe(false) -- 14.1 studs
		t.expect(ExhibitLogic.atCollector(pad + Vector3.new(0, 11, 0), pad)).toBe(false)
		t.expect(ExhibitLogic.atCollector(pad + Vector3.new(0, 3, 300), pad)).toBe(false)
	end)

	-- Remote validation -----------------------------------------------------------------------------

	t.test("ExhibitAction argument specs refuse unknown actions, bad types, NaN and extra arguments", function()
		local Validate =
			require(ServerScriptService:WaitForChild("Server"):WaitForChild("Net"):WaitForChild("Validate")) :: any
		local specs = ExhibitLogic.ARG_SPECS
		local good: { { any } } = {
			{ "collect" },
			{ "auto" },
			{ "place", "abc", 3 },
			{ "remove", nil, 14 },
			{ "buySlot", nil, 1 },
		}
		for _, args in good do
			t.expect((Validate.args(specs, table.unpack(args, 1, 3)))).toBe(true)
		end
		local bad: { { any } } = {
			{ "nuke" },
			{ 1 },
			{ nil },
			{ "place", 7, 1 },
			{ "place", string.rep("x", 65), 1 },
			{ "place", "abc", NAN },
			{ "place", "abc", math.huge },
			{ "place", "abc", 2.5 },
			{ "place", "abc", 0 },
			{ "place", "abc", 15 },
			{ "place", "abc", "1" },
			{ "remove", nil, -1 },
		}
		-- three arguments each (the client's own shape), so only the bad value can be refused
		for _, args in bad do
			t.expect((Validate.args(specs, table.unpack(args, 1, 3)))).toBe(false)
		end
		t.expect((Validate.args(specs, "collect", nil, nil, "extra"))).toBe(false)
	end)

	t.test("place: owned pet, whole active slot, not in a trade; everything else is refused", function()
		local owned = pets({ A = 1, B = 2 })
		t.expect((ExhibitLogic.checkPlace(owned, "A", 1, 4))).toBe(true)
		local cases: { { any } } = {
			{ "A", NAN, "args" },
			{ "A", math.huge, "args" },
			{ "A", -1, "args" },
			{ "A", 0, "args" },
			{ "A", 2.5, "args" },
			{ "A", 15, "args" },
			{ "A", "1", "args" },
			{ nil, 1, "args" },
			{ 12, 1, "args" },
			{ "", 1, "args" },
			{ string.rep("x", 65), 1, "args" },
			{ "A", 5, "slot locked" }, -- 4 active slots
			{ "A", 14, "slot locked" },
			{ "forged", 1, "not owned" },
			{ "other-players-uid", 2, "not owned" },
		}
		for _, case in cases do
			local ok, why = ExhibitLogic.checkPlace(owned, case[1], case[2], 4)
			t.expect(ok).toBe(false)
			t.expect(why).toBe(case[3])
		end
		local inTrade = function(id: string): boolean
			return id == "B"
		end
		t.expect(select(2, ExhibitLogic.checkPlace(owned, "B", 1, 4, inTrade))).toBe("in trade")
		t.expect((ExhibitLogic.checkPlace(owned, "A", 1, 4, inTrade))).toBe(true)
		-- every refusal the player can see has a toast text
		for _, reason in { "slot locked", "not owned", "in trade", "too far", "not enough coins" } do
			t.expect(type(UiText.reason[reason])).toBe("string")
		end
	end)

	t.test("place moves a pet between slots and swaps out the pet that held the slot", function()
		local map, replaced = ExhibitLogic.place({ ["1"] = "A", ["2"] = "B" }, "A", 2)
		t.expect(map["1"]).toBe(nil)
		t.expect(map["2"]).toBe("A")
		t.expect(replaced).toBe("B")
		local map2, replaced2 = ExhibitLogic.place({ ["1"] = "A" }, "C", 3)
		t.expect(map2["1"]).toBe("A")
		t.expect(map2["3"]).toBe("C")
		t.expect(replaced2).toBe(nil)
		t.expect(ExhibitLogic.slotOf({ ["7"] = "X", ["2"] = "X" }, "X")).toBe(2)
		t.expect(ExhibitLogic.slotOf({ ["7"] = "X" }, "Y")).toBe(nil)
		-- remove: a whole slot that holds a pet
		t.expect((ExhibitLogic.checkRemove({ ["3"] = "A" }, 3))).toBe(true)
		t.expect((ExhibitLogic.checkRemove({ ["3"] = "A" }, 3, "A"))).toBe(true)
		t.expect(select(2, ExhibitLogic.checkRemove({ ["3"] = "B" }, 3, "A"))).toBe("stale")
		t.expect(select(2, ExhibitLogic.checkRemove({ ["3"] = "A" }, 4))).toBe("empty")
		t.expect(select(2, ExhibitLogic.checkRemove({ ["3"] = "A" }, NAN))).toBe("args")
		t.expect(select(2, ExhibitLogic.checkRemove({ ["3"] = "A" }, 3.5))).toBe("args")
	end)

	-- Auto fill and Best pets ------------------------------------------------------------------------

	t.test("auto fill (join, catch) puts the strongest unplaced pets on empty active slots only", function()
		local owned = pets({ A = 1, B = 5, C = 3, D = 9, E = 2 })
		-- slot 2 holds the player's choice (A, weak): it stays; empty slots 1, 3, 4 take D, B, C
		local map, changed = ExhibitLogic.fill({ ["2"] = "A" }, owned, 4, incomeOf)
		t.expect(changed).toBe(true)
		t.expect(map["1"]).toBe("D")
		t.expect(map["2"]).toBe("A")
		t.expect(map["3"]).toBe("B")
		t.expect(map["4"]).toBe("C")
		t.expect(map["5"]).toBe(nil)
		-- full already: nothing changes
		local _, again = ExhibitLogic.fill(map, owned, 4, incomeOf)
		t.expect(again).toBe(false)
		-- references to pets that are gone are dropped; trade-offered pets are skipped
		local skip = function(id: string): boolean
			return id == "D"
		end
		local map3 = ExhibitLogic.fill({ ["1"] = "gone" }, owned, 2, incomeOf, skip)
		t.expect(map3["1"]).toBe("B")
		t.expect(map3["2"]).toBe("C")
		-- the first catch goes to slot 1 (GAME_SPEC §9 step 3)
		local first = ExhibitLogic.fill({}, pets({ fawn = 0.9 }), 4, incomeOf)
		t.expect(first["1"]).toBe("fawn")
		t.expect(count(first)).toBe(1)
	end)

	t.test("only canonical slot keys count: '0', '-1', '01', '1.0' never earn or show and are cleaned", function()
		t.expect(ExhibitLogic.slotFromKey("1")).toBe(1)
		t.expect(ExhibitLogic.slotFromKey("14")).toBe(14)
		for _, bad in { "0", "-1", "01", "1.0", "15", "", "x", " 1", "nan", "inf" } :: { any } do
			t.expect(ExhibitLogic.slotFromKey(bad)).toBe(nil)
		end
		t.expect(ExhibitLogic.slotFromKey(1)).toBe(nil) -- profile keys are strings
		local owned = pets({ A = 5, B = 3, C = 1 })
		local damaged = { ["0"] = "A", ["01"] = "B", ["2"] = "C" }
		t.expect(ExhibitLogic.activeCount(damaged, owned, 4)).toBe(1)
		t.expect(ExhibitLogic.slotOf(damaged, "A")).toBe(nil)
		local drawn = ExhibitLogic.decodeShow(ExhibitLogic.encodeShow(damaged, owned, 4))
		t.expect(count(drawn)).toBe(1)
		t.expect(drawn[2] ~= nil).toBe(true)
		-- the join auto-fill drops the bad keys and shows A and B on real slots
		local map, changed = ExhibitLogic.fill(damaged, owned, 4, incomeOf)
		t.expect(changed).toBe(true)
		t.expect(map["0"]).toBe(nil)
		t.expect(map["01"]).toBe(nil)
		t.expect(map["1"]).toBe("A")
		t.expect(map["2"]).toBe("C")
		t.expect(map["3"]).toBe("B")
	end)

	t.test("Best pets keeps the strongest pets where they are and fills the rest by strength", function()
		local owned = pets({ A = 1, B = 5, C = 3, D = 9, E = 2 })
		local map, changed = ExhibitLogic.best({ ["1"] = "A", ["2"] = "B", ["9"] = "E" }, owned, 3, incomeOf)
		t.expect(changed).toBe(true)
		t.expect(map["2"]).toBe("B") -- in the top 3: kept in place
		t.expect(map["1"]).toBe("D")
		t.expect(map["3"]).toBe("C")
		t.expect(map["9"]).toBe(nil) -- above the active slots: cleared
		t.expect(count(map)).toBe(3)
		local _, same = ExhibitLogic.best(map, owned, 3, incomeOf)
		t.expect(same).toBe(false)
		-- ties are broken by id, so every client and the server agree
		local tie = ExhibitLogic.best({}, pets({ b = 1, a = 1, c = 1 }), 2, incomeOf)
		t.expect(tie["1"]).toBe("a")
		t.expect(tie["2"]).toBe("b")
	end)

	t.test("Show picks the lowest free slot, or swaps out the weakest pet when the exhibit is full", function()
		local owned = pets({ A = 4, B = 1, C = 3, D = 2, N = 9 })
		t.expect(ExhibitLogic.showTarget({ ["1"] = "A", ["3"] = "C" }, owned, 4, incomeOf)).toBe(2)
		local full = { ["1"] = "A", ["2"] = "B", ["3"] = "C", ["4"] = "D" }
		local slot, out = ExhibitLogic.showTarget(full, owned, 4, incomeOf)
		t.expect(slot).toBe(2)
		t.expect(out).toBe("B")
		t.expect(ExhibitLogic.activeCount(full, owned, 4)).toBe(4)
		t.expect(ExhibitLogic.activeCount(full, owned, 3)).toBe(3)
		t.expect(ExhibitLogic.showTarget({}, owned, 0, incomeOf)).toBe(nil)
	end)

	-- Drawing model ----------------------------------------------------------------------------------

	t.test("locked pedestals: Coin slots with their prices in order, then the pass and VIP slots", function()
		local prices = Economy.SLOT_COSTS
		t.expect(#prices).toBe(6)
		t.expect(Economy.MAX_SLOTS).toBe(14)
		-- fresh profile: 4 open, 6 Coin slots (only the first buyable now), 3 pass, 1 VIP
		local plan = ExhibitLogic.slotPlan(4, 0)
		t.expect(#plan).toBe(14)
		for i = 1, 4 do
			t.expect(plan[i].state).toBe("open")
		end
		for i = 5, 10 do
			t.expect(plan[i].state).toBe("buy")
			t.expect(plan[i].level).toBe(i - 4)
			t.expect(plan[i].price).toBe(prices[i - 4])
			t.expect(plan[i].next).toBe(i == 5)
		end
		t.expect(plan[5].price).toBe(400) -- GAME_SPEC §9 step 7: the first slot hint
		for i = 11, 13 do
			t.expect(plan[i].state).toBe("pass")
		end
		t.expect(plan[14].state).toBe("vip")
		-- with the Exhibit Pass and 2 slots bought: 9 open, 4 Coin slots, VIP last
		local withPass = ExhibitLogic.slotPlan(4 + 2 + 3, 2)
		t.expect(withPass[9].state).toBe("open")
		t.expect(withPass[10].state).toBe("buy")
		t.expect(withPass[10].level).toBe(3)
		t.expect(withPass[10].next).toBe(true)
		t.expect(withPass[13].level).toBe(6)
		t.expect(withPass[14].state).toBe("vip")
		-- VIP only, all Coin slots bought: 11 open, then the 3 pass slots
		local vipOnly = ExhibitLogic.slotPlan(4 + 6 + 1, 6)
		t.expect(vipOnly[11].state).toBe("open")
		t.expect(vipOnly[12].state).toBe("pass")
		t.expect(vipOnly[14].state).toBe("pass")
		-- everything: 14 open
		local all = ExhibitLogic.slotPlan(14, 6)
		t.expect(all[14].state).toBe("open")
		-- garbage in: still 14 pedestals, nothing open
		local bad = ExhibitLogic.slotPlan(NAN, NAN)
		t.expect(#bad).toBe(14)
		t.expect(bad[1].state).toBe("buy")
	end)

	t.test("descriptors and the replicated exhibit string round-trip; only active slots are sent", function()
		-- rev 51: the season stamp is gone; its field stays empty so the grade keeps its place
		local rec = { sp = "birch_fawn", sz = 1.37, va = "golden", stars = 3, st = "s1" }
		local desc = ExhibitLogic.descriptor(rec :: any)
		t.expect(desc).toBe("birch_fawn:1.37:golden:3:")
		local d = ExhibitLogic.parseDescriptor(desc)
		t.expect(d.sp).toBe("birch_fawn")
		t.expect(d.sz).toBe(1.37)
		t.expect(d.va).toBe("golden")
		t.expect(d.stars).toBe(3)
		t.expect(d.st).toBe(nil)
		t.expect(ExhibitLogic.parseDescriptor("birch_fawn:1.37:golden:3:s1").st).toBe(nil)
		-- the follower's short form and garbage
		local plain = ExhibitLogic.parseDescriptor("moss_bun:nan:")
		t.expect(plain.sz).toBe(1)
		t.expect(plain.va).toBe("normal")
		t.expect(plain.stars).toBe(1)
		t.expect(plain.st).toBe(nil)
		t.expect(ExhibitLogic.parseDescriptor("")).toBe(nil)
		t.expect(ExhibitLogic.parseDescriptor(":1:normal")).toBe(nil)
		t.expect(ExhibitLogic.parseDescriptor(42)).toBe(nil)
		t.expect(ExhibitLogic.parseDescriptor("x:99:normal:9").sz).toBe(3)
		t.expect(ExhibitLogic.parseDescriptor("x:1:normal:9").stars).toBe(Economy.MAX_STAR)
		-- the base string: active slots only, ascending
		local owned = {
			a = { sp = "birch_fawn", sz = 1, va = "normal", stars = 1 },
			b = { sp = "moss_bun", sz = 2, va = "frost", stars = 2 },
			c = { sp = "reedling", sz = 1, va = "normal", stars = 1 },
		}
		local text = ExhibitLogic.encodeShow({ ["3"] = "b", ["1"] = "a", ["9"] = "c", ["2"] = "gone" }, owned, 4)
		t.expect(text).toBe("1=birch_fawn:1:normal:1:;3=moss_bun:2:frost:2:")
		local show = ExhibitLogic.decodeShow(text)
		t.expect(show[1]).toBe("birch_fawn:1:normal:1:")
		t.expect(show[3]).toBe("moss_bun:2:frost:2:")
		t.expect(count(show)).toBe(2)
		t.expect(count(ExhibitLogic.decodeShow("0=x;15=y;abc;=z;4="))).toBe(0)
		t.expect(count(ExhibitLogic.decodeShow(nil))).toBe(0)
		-- 14 pets at the longest names still fit an attribute comfortably
		local many, full = {}, {}
		for i = 1, 14 do
			many[`p{i}`] = { sp = "silverbirch_stag", sz = 2.59, va = "crystal", stars = 5, sk = 9 }
			full[tostring(i)] = `p{i}`
		end
		t.expect(#ExhibitLogic.encodeShow(full, many, 14) < 1000).toBe(true)
		t.expect(count(ExhibitLogic.decodeShow(ExhibitLogic.encodeShow(full, many, 14)))).toBe(14)
	end)

	t.test("pets on show at their real relative size: bigger pets stand bigger, capped by the slot's room", function()
		-- spec rev 130 (owner 2026-12-06): ExhibitSize.baseScale of the world size; tests/ExhibitSize.spec
		-- checks every species in every slot
		local ExhibitSize = require(Shared.Config.ExhibitSize) :: any
		local room = ExhibitLogic.slotRoom(4)
		local width, length, tallest = 2, 4, 3
		local prev = 0
		for _, world in { 0.72, 0.9, 1.1, 1.4, 1.9, 2.3 } do
			local s = ExhibitLogic.showScale(world, width, length, tallest, room)
			t.expect(s >= prev).toBe(true)
			t.expect(s * tallest <= room.height + 1e-9).toBe(true)
			t.expect(ExhibitLogic.footprintHalf(width * s, length * s) <= room.halfLength + 1e-9).toBe(true)
			prev = s
		end
		t.expect(close((ExhibitLogic.showScale(0.72, width, length, tallest, room)), 0.72 * ExhibitSize.baseScale))
			.toBe(true)
		-- a tall species is held by its height
		local tall, capped = ExhibitLogic.showScale(4, 0.5, 0.5, 8, room)
		t.expect(capped).toBe(true)
		t.expect(close(tall, room.height / 8)).toBe(true)
		-- the rooms stand between real pedestals (HubLayout): neighbours' rooms keep a gap
		local HubLayout = require(Shared.HubLayout) :: any
		local layout = HubLayout.base(1)
		local gap = (layout.pedestals[1].Position - layout.pedestals[2].Position).Magnitude
		t.expect(gap - 2 * ExhibitLogic.slotRoom(1).halfWidth >= ExhibitSize.gap - 1e-9).toBe(true)
		t.expect(#layout.pedestals).toBe(Economy.MAX_SLOTS)
		-- bad input stays finite
		local s = ExhibitLogic.showScale(NAN, NAN, NAN, NAN, room)
		t.expect(s == s and s > 0).toBe(true)
	end)

	-- Studio B68-2 (ANM-01-AC4, D1): the pivot's own 0.2 bob on top of PetAnim's idle lifted every pet
	-- 0.24 studs off its pedestal (AC: 0.1). The pivot now stays on the pedestal top and only turns; the
	-- lowest part with PetAnim's idle is PetAnim.spec "ANM-01-AC4 B68-2". (Was: "a gentle bob never below
	-- the pedestal", which held the 0.2 bob the AC rules out.)
	t.test("idle motion: the pivot stays on the pedestal top (no bob) and looks slowly left and right", function()
		local maxYaw = 0
		for i = 0, 400 do
			local tt = i * 0.05
			local pivot = ExhibitLogic.idlePivot(tt, 1.3)
			local yaw = ExhibitLogic.idleYaw(tt, 1.3)
			t.expect(pivot.Position.Magnitude).toBe(0) -- never lifted or shifted
			-- a turn about the vertical only, by the idle look's yaw
			t.expect(math.abs(pivot.UpVector.Y - 1) < 1e-6).toBe(true)
			t.expect(math.abs(math.atan2(-pivot.LookVector.X, -pivot.LookVector.Z) - yaw) < 1e-5).toBe(true)
			t.expect(math.abs(yaw) <= ExhibitLogic.TURN_ANGLE + 1e-9).toBe(true)
			maxYaw = math.max(maxYaw, math.abs(yaw))
		end
		t.expect(maxYaw > ExhibitLogic.TURN_ANGLE * 0.5).toBe(true) -- it does move
		-- neighbouring pedestals are out of step on every pen (the phase is a pure function of base and
		-- slot, so every client draws the same motion)
		for base = 1, 10 do
			for slot = 1, Economy.MAX_SLOTS do
				local ph = ExhibitLogic.phase(base, slot)
				t.expect(ph >= 0 and ph < 2 * math.pi).toBe(true)
				if slot < Economy.MAX_SLOTS then
					t.expect(math.abs(ph - ExhibitLogic.phase(base, slot + 1)) > 0.3).toBe(true)
				end
			end
		end
		local y = ExhibitLogic.idleYaw(NAN, NAN)
		local pv = ExhibitLogic.idlePivot(NAN, NAN)
		t.expect(y == y and pv.Position.Magnitude == 0 and pv.LookVector.Z == pv.LookVector.Z).toBe(true)
	end)

	-- Labels (owner review 2026-12-04: front- and back-row tags overlapped) ---------------------------

	local function overlaps(a: any, b: any): boolean
		return math.abs(a.x - b.x) * 2 < a.w + b.w and math.abs(a.y - b.y) * 2 < a.h + b.h
	end

	t.test("declutter: shown labels never overlap; pinned labels always show; the nearest wins", function()
		-- nearest first: a far label under a near one hides, a free one stays
		local near = { x = 100, y = 100, w = 80, h = 30, depth = 10 }
		local far = { x = 120, y = 110, w = 80, h = 30, depth = 20 }
		local free = { x = 400, y = 100, w = 80, h = 30, depth = 25 }
		local shown = ExhibitLogic.declutter({ far, near, free }, 4)
		t.expect(shown[1]).toBe(false)
		t.expect(shown[2]).toBe(true)
		t.expect(shown[3]).toBe(true)
		-- a pinned card (the focus card, a collector board) wins over a nearer tag
		local card = { x = 110, y = 100, w = 250, h = 100, depth = 30, pinned = true }
		local under = ExhibitLogic.declutter({ near, card }, 4)
		t.expect(under[1]).toBe(false)
		t.expect(under[2]).toBe(true)
		-- the padding keeps a gap: 3 px apart is not enough with a 4 px pad
		local a = { x = 0, y = 0, w = 10, h = 10, depth = 1 }
		local b = { x = 13, y = 0, w = 10, h = 10, depth = 2 } -- 3 px apart
		t.expect(ExhibitLogic.declutter({ a, b }, 4)[2]).toBe(false)
		t.expect(ExhibitLogic.declutter({ a, b }, 1)[2]).toBe(true)
		-- NaN boxes never show; 300 random boxes: no two shown overlap, every hidden one hits a shown one
		t.expect(ExhibitLogic.declutter({ { x = NAN, y = 0, w = 1, h = 1, depth = 1 } }, 0)[1]).toBe(false)
		local seed = 12345
		local function rnd(): number
			seed = (seed * 1103515245 + 12345) % 2147483648
			return seed / 2147483648
		end
		local list = {}
		for i = 1, 300 do
			list[i] = { x = rnd() * 800, y = rnd() * 400, w = 20 + rnd() * 90, h = 10 + rnd() * 30, depth = rnd() * 30 }
		end
		local on = ExhibitLogic.declutter(list, 0)
		local nShown = 0
		for i, r in list do
			if on[i] then
				nShown += 1
				for j, q in list do
					if j ~= i and on[j] then
						t.expect(overlaps(r, q)).toBe(false)
					end
				end
			else
				local hit = false
				for j, q in list do
					if on[j] and q.depth <= r.depth and overlaps(r, q) then
						hit = true
					end
				end
				t.expect(hit).toBe(true)
			end
		end
		t.expect(nShown > 10 and nShown < 300).toBe(true)
	end)

	t.test("pet tags: solid to 20 studs, gone at 30; a back-row tag sits 2.5 above its front-row tag", function()
		t.expect(ExhibitLogic.tagFade(5)).toBe(0)
		t.expect(ExhibitLogic.tagFade(20)).toBe(0)
		t.expect(close(ExhibitLogic.tagFade(25), 0.5)).toBe(true)
		t.expect(ExhibitLogic.tagFade(30)).toBe(1)
		t.expect(ExhibitLogic.tagFade(NAN)).toBe(1)
		local h = 1.15
		-- a pet in front (head 5.4) and a smaller one behind (head 5): lifted to the front tag + 2.5
		local ys = ExhibitLogic.tagHeights({ [1] = 5.4, [8] = 5 }, h)
		t.expect(close(ys[1], 5.4 + ExhibitLogic.TAG_GAP + h / 2)).toBe(true)
		t.expect(close(ys[8], ys[1] + ExhibitLogic.ROW_GAP)).toBe(true)
		-- a tall pet in front with a pet behind: its tag stays low enough that the full gap fits under
		-- the awning; without a pet behind it sits on its head
		local tall = ExhibitLogic.tagHeights({ [2] = 6.7, [9] = 5.4, [5] = 6.7 }, h)
		t.expect(close(tall[2], ExhibitLogic.TAG_CEILING - ExhibitLogic.ROW_GAP)).toBe(true)
		t.expect(close(tall[9], ExhibitLogic.TAG_CEILING)).toBe(true)
		t.expect(close(tall[9] - tall[2], ExhibitLogic.ROW_GAP)).toBe(true)
		t.expect(close(tall[5], 6.7 + ExhibitLogic.TAG_GAP + h / 2)).toBe(true)
		-- a tag never sinks into its own pet; an empty front slot lifts nothing
		local own = ExhibitLogic.tagHeights({ [3] = 3, [10] = 9.6 }, h)
		t.expect(close(own[10], 9.6 + ExhibitLogic.TAG_GAP + h / 2)).toBe(true)
		local alone = ExhibitLogic.tagHeights({ [11] = 6 }, h)
		t.expect(close(alone[11], 6 + ExhibitLogic.TAG_GAP + h / 2)).toBe(true)
		t.expect(ExhibitLogic.tagHeights({ [4] = NAN }, h)[4]).toBe(nil)
	end)

	t.test("from the plaza (pitch 0-30, 4-20 studs out) no back-row tag meets its front-row tag", function()
		local HubLayout = require(Shared.HubLayout) :: any
		local layout = HubLayout.base(1)
		local cf = layout.cframe
		local ground = cf.Position.Y
		local W, H = 3.6, 1.15 -- ExhibitController's tag size
		local function project(cam: Vector3, look: Vector3, p: Vector3): (number, number, number)
			local fwd = (look - cam).Unit
			local right = fwd:Cross(Vector3.new(0, 1, 0)).Unit
			local up = right:Cross(fwd)
			local d = p - cam
			local z = d:Dot(fwd)
			return d:Dot(right) / z, -d:Dot(up) / z, z
		end
		local seen, meet = 0, 0
		for _, s in { 4, 8, 12, 16, 20 } do
			for _, pitch in { 0, 10, 20, 30 } do
				for _, xc in { -10, 0, 10 } do
					for _, hh in { { 4.8, 1.5 }, { 4.8, 4.8 }, { 2, 2 }, { 1.5, 4.8 }, { 3.5, 2.5 } } do
						local heads = {}
						for slot = 1, 7 do
							heads[slot] = layout.pedestals[slot].Position.Y - ground + hh[1]
							heads[slot + 7] = layout.pedestals[slot + 7].Position.Y - ground + hh[2]
						end
						local ys = ExhibitLogic.tagHeights(heads, H)
						local r = math.rad(pitch)
						local head = cf:PointToWorldSpace(Vector3.new(xc, 5.3, -s))
						local cam = cf:PointToWorldSpace(Vector3.new(xc, 5.3 + 12 * math.sin(r), -s - 12 * math.cos(r)))
						local rects = {}
						for slot = 1, 14 do
							local top = layout.pedestals[slot].Position
							local at = Vector3.new(top.X, ground + ys[slot], top.Z)
							local x, y, z = project(cam, head, at)
							if z > 0.1 and (at - cam).Magnitude <= ExhibitLogic.TAG_RANGE then
								rects[slot] = { x = x, y = y, w = W / z, h = H / z, depth = z }
							end
						end
						for slot = 1, 7 do
							local a, b = rects[slot], rects[slot + 7]
							if a and b then
								seen += 1
								if overlaps(a, b) then
									meet += 1
								end
							end
						end
						-- and what is left over is hidden: no two shown tags overlap
						local list = {}
						for _, rr in rects do
							table.insert(list, rr)
						end
						local on = ExhibitLogic.declutter(list, 0)
						for i, a in list do
							for j, b in list do
								if i < j and on[i] and on[j] then
									t.expect(overlaps(a, b)).toBe(false)
								end
							end
						end
					end
				end
			end
		end
		t.expect(seen > 100).toBe(true)
		t.expect(meet).toBe(0)
	end)

	t.test("income text: one decimal under 100, whole numbers with separators, then K/M", function()
		t.expect(ExhibitLogic.incomeText(0.9)).toBe("0.9")
		t.expect(ExhibitLogic.incomeText(7)).toBe("7")
		t.expect(ExhibitLogic.incomeText(12.56)).toBe("12.5")
		t.expect(ExhibitLogic.incomeText(1500)).toBe("1,500")
		t.expect(ExhibitLogic.incomeText(123456)).toBe("123K")
		t.expect(ExhibitLogic.incomeText(NAN)).toBe("0")
		t.expect(ExhibitLogic.incomeText(-3)).toBe("0")
		for _, key in { "empty", "buySlot", "collect", "collected", "show", "takeOff", "best", "onShow" } do
			t.expect(type(UiText.exhibit[key])).toBe("string")
		end
	end)

	-- Engine ----------------------------------------------------------------------------------------------

	t.test("EXH-01-AC1 engine (Codex B11): every player holds a different base, no base keeps a leaver", function()
		if not RunService:IsRunning() or not RunService:IsStudio() or #Players:GetPlayers() == 0 then
			t.skip("needs Play in Studio with players (Test > Clients and Servers for the join journal)")
		end
		local Server = ServerScriptService.Server
		local Exhibit = require(Server.Systems.Exhibit) :: any
		local PlayerData = require(Server.Data.PlayerData) :: any
		local HubLayout = require(Shared.HubLayout) :: any
		armJournal(Exhibit, PlayerData, HubLayout.BASE_COUNT)
		local held: { [number]: any } = {}
		for _, p in Players:GetPlayers() do
			local index = p:GetAttribute("BaseIndex")
			t.expect(`{p.Name} base:{type(index)}`).toBe(`{p.Name} base:number`)
			t.expect(`{p.Name} shares base:{held[index] ~= nil}`).toBe(`{p.Name} shares base:false`)
			held[index] = p
			t.expect(Exhibit.baseOwner(index)).toBe(p)
			local m = baseModelOf(index)
			if m then
				t.expect(m:GetAttribute("OwnerId")).toBe(p.UserId)
			end
		end
		-- no base keeps an owner who is not in the server
		for i = 1, HubLayout.BASE_COUNT do
			local owner = Exhibit.baseOwner(i)
			local present = owner == nil or owner.Parent == Players
			t.expect(`base {i} owner present:{present}`).toBe(`base {i} owner present:true`)
			local m = baseModelOf(i)
			local ownerId = m and m:GetAttribute("OwnerId")
			if ownerId ~= nil then
				local match = held[i] ~= nil and held[i].UserId == ownerId
				t.expect(`base {i} OwnerId held:{match}`).toBe(`base {i} OwnerId held:true`)
			end
		end
		print(`[EXH-01 B11] {#Players:GetPlayers()} players on different bases; journal {#journal.entries} entries`)
	end)

	t.test("EXH-01-AC1 engine (Codex B11): a real leaver's base is cleared and goes to the next joiner", function()
		local leaves: { any }, joins: { any } = {}, {}
		for _, e in journal.entries do
			table.insert(if e.kind == "leave" then leaves else joins, e)
		end
		local joinAfterLeave = false
		for _, j in joins do
			for _, l in leaves do
				if j.at >= l.at then
					joinAfterLeave = true
				end
			end
		end
		if not RunService:IsRunning() or not journal.armed or #leaves == 0 or not joinAfterLeave then
			t.skip(`needs the journal armed, then a client closed and one started (leaves {#leaves}, joins {#joins})`)
		end
		for _, l in leaves do
			t.expect(`{l.name} left with a base:{type(l.index) == "number"}`).toBe(`{l.name} left with a base:true`)
			t.expect(`{l.name} base {l.index} cleared:{l.cleared}`).toBe(`{l.name} base {l.index} cleared:true`)
		end
		for _, j in joins do
			t.expect(`{j.name} got a base:{type(j.index) == "number"}`).toBe(`{j.name} got a base:true`)
			local lowest = j.index == j.lowestFree
			t.expect(`{j.name} base {j.index} lowest free:{lowest}`).toBe(`{j.name} base {j.index} lowest free:true`)
		end
		-- the freed base went to the next joiner (first free in claim order, ExhibitLogic.claimBase)
		local reused = false
		for _, j in joins do
			for _, l in leaves do
				if j.at >= l.at and j.index == l.index then
					reused = true
				end
			end
		end
		t.expect(`a freed base reused:{reused}`).toBe("a freed base reused:true")
		print(
			`[EXH-01 B11] {#leaves} leaves and {#joins} joins: bases cleared, joiners on the first free base in claim order`
		)
	end)

	t.test("EXH-01-AC3 engine (Codex B11): a real rejoin after 10 min away gets the stored amount and cap", function()
		local Away = if RunService:IsRunning() then require(ServerScriptService.Server.Systems.Away) :: any else nil
		local rejoin: any = nil
		for _, e in journal.entries do
			local left = e.rejoinOf and journal.entries[e.rejoinOf]
			if
				Away
				and e.kind == "join"
				and left
				and not left.qa
				and (e.awayFor or 0) >= Away.MIN_SECONDS
				and (left.lastStored or 0) >= 1
			then
				rejoin = e
			end
		end
		if not rejoin then
			t.skip("needs a player without a QA backup to leave with Coins in the collector and rejoin 10 min later")
		end
		local left = journal.entries[rejoin.rejoinOf]
		local away = rejoin.away
		t.expect(`{rejoin.name} away card:{away ~= nil}`).toBe(`{rejoin.name} away card:true`)
		t.expect(away.seconds >= Away.MIN_SECONDS).toBe(true)
		t.expect(math.abs(away.seconds - rejoin.awayFor) <= 30).toBe(true)
		-- nothing accrues while away: the card shows at least what the collector held at the leave
		-- (plus the last ticks before the save) and the cap is never under it
		t.expect(away.stored >= left.lastStored).toBe(true)
		t.expect(away.cap >= away.stored).toBe(true)
		print(
			`[EXH-01 B11] {rejoin.name} rejoined after {rejoin.awayFor} s: card {away.stored} (left with {left.lastStored}), cap {away.cap}`
		)
	end)

	t.test("EXH-01 engine: base, AC2 accrual and collect, ExhibitAction refusals on the live player", function()
		local p = QaTarget.player()
		if not RunService:IsRunning() or not p then
			t.skip("needs Play with a player")
		end
		local Server = ServerScriptService.Server
		local Exhibit = require(Server.Systems.Exhibit) :: any
		local Pets = require(Server.Systems.Pets) :: any
		local Perks = require(Server.Systems.Perks) :: any
		local Sync = require(Server.Systems.Sync) :: any
		local PlayerData = require(Server.Data.PlayerData) :: any
		local Movement = require(Server.Systems.Movement) :: any
		local HubLayout = require(Shared.HubLayout) :: any
		local Workspace = game:GetService("Workspace")
		local profile = PlayerData.get(p)
		t.expect(profile ~= nil).toBe(true)
		PlayerData.markQA(p)
		local saved = {
			pets = PlayerData.deepCopy(profile.pets),
			exhibit = PlayerData.deepCopy(profile.exhibit),
			collector = PlayerData.deepCopy(profile.collector),
			coins = profile.coins,
			stats = PlayerData.deepCopy(profile.stats),
			album = PlayerData.deepCopy(profile.album),
		}
		local ok, err = pcall(function()
			-- AC1 on the live player: a base, published on the player and the nameplate
			local index = Exhibit.baseIndex(p)
			t.expect(type(index)).toBe("number")
			t.expect(p:GetAttribute("BaseIndex")).toBe(index)
			t.expect(Exhibit.baseOwner(index)).toBe(p)
			local base = Workspace:FindFirstChild("World")
				and Workspace.World:FindFirstChild("Hub")
				and Workspace.World.Hub.Bases:FindFirstChild(`Base{index}`)
			if base then
				t.expect(base:GetAttribute("OwnerId")).toBe(p.UserId)
			end
			-- freeing and assigning again: the attributes go and come back, the first free base in
			-- claim order (rev 112: nearest the zone 1 gate first)
			Exhibit.unassign(p)
			t.expect(p:GetAttribute("BaseIndex")).toBe(nil)
			t.expect(p:GetAttribute("Exhibit")).toBe(nil)
			t.expect(Exhibit.baseOwner(index)).toBe(nil)
			local again = Exhibit.assign(p)
			t.expect(type(again)).toBe("number")
			t.expect(p:GetAttribute("BaseIndex")).toBe(again)
			for _, i in HubLayout.CLAIM_ORDER do
				if i == again then
					break
				end
				t.expect(Exhibit.baseOwner(i) ~= nil).toBe(true)
			end

			-- AC2: three Birch Commons on slots 1-3: plain, Frost and two stars. Since rev 51 size pays
			-- nothing and since rev 122 the variant pays nothing, so the rates come from the stars (the
			-- live Economy numbers, not hard-coded). The collection holds only these three during the test (the tester's own pets
			-- are restored). Spark grade C (x1.00, spec rev 39) keeps the rates exact; a grant without a
			-- grade is C (x1.00, spec rev 170), and Spark.spec covers the factor of every grade.
			profile.pets = {}
			local one = Pets.grant(p, { sp = "birch_fawn", sz = 1, va = "normal", sk = 4 }, "qa")
			local two = Pets.grant(p, { sp = "birch_fawn", sz = 2, va = "frost", sk = 4 }, "qa")
			local four = Pets.grant(p, { sp = "birch_fawn", sz = 1.6, va = "normal", stars = 2, sk = 4 }, "qa")
			local rate = 1 + 1 + Economy.STAR_INCOME -- x the Common Birch base (1); Frost earns as Normal
			table.clear(profile.exhibit)
			for slot, rec in { one, two, four } do
				local placed, why = Exhibit.handle(p, "place", rec.id, slot)
				t.expect(placed).toBe(true)
				t.expect(why).toBe(nil)
			end
			local mult = Exhibit.incomeMult(p)
			t.expect(close(Exhibit.incomePerSecond(p), rate * mult, 1e-6)).toBe(true)
			local show = ExhibitLogic.decodeShow(p:GetAttribute("Exhibit"))
			t.expect(count(show)).toBe(3)
			t.expect(p:GetAttribute("ExhibitSlots")).toBe(Exhibit.slotCount(p))
			profile.collector.stored = 0
			-- spec rev 150: no active play during the exact-rate check (a catch earlier in the run would
			-- raise the accrual; tests/Activity.spec covers it)
			Perks.setActiveUntil(p, 0)
			for _ = 1, 60 do
				Exhibit.accrue(p, 1)
			end
			t.expect(math.abs(profile.collector.stored - 60 * rate * mult) <= rate * mult).toBe(true)
			t.expect(p:GetAttribute("CollectorStored")).toBe(math.floor(profile.collector.stored))
			local coins0 = profile.coins
			local paid = Exhibit.collect(p)
			t.expect(math.abs(paid - 60 * rate * mult) <= rate * mult).toBe(true)
			t.expect(profile.coins).toBe(coins0 + paid)
			t.expect(profile.collector.stored < 1).toBe(true)
			t.expect(p:GetAttribute("CollectorStored")).toBe(0)
			t.expect(Exhibit.collect(p)).toBe(0) -- nothing left to pay

			-- refusals through the handler change nothing
			local before = HttpService:JSONEncode(profile.exhibit)
			local coinsBefore = profile.coins
			local refused: { { any } } = {
				{ "place", "forged-uid", 4, "not owned" },
				{ "place", one.id, NAN, "args" },
				{ "place", one.id, 2.5, "args" },
				{ "place", one.id, Economy.MAX_SLOTS + 1, "args" },
				{ "remove", nil, 0, "args" },
				{ "remove", nil, Economy.MAX_SLOTS, "quiet" }, -- empty slot
				{ "teleport", nil, nil, "args" },
			}
			if Exhibit.slotCount(p) < Economy.MAX_SLOTS then
				table.insert(refused, { "place", one.id, Economy.MAX_SLOTS, "slot locked" })
			end
			for _, case in refused do
				local okX, whyX = Exhibit.handle(p, case[1], case[2], case[3])
				t.expect(okX).toBe(false)
				t.expect(whyX).toBe(case[4])
			end
			-- the remote collect needs the character at its own pad: 40 studs out into the plaza it is
			-- refused and nothing is paid; back at the pad it pays
			local character = p.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			t.expect(root ~= nil).toBe(true)
			local layout = HubLayout.base(again)
			local pad = layout.collector.Position
			local home = character:GetPivot()
			character:PivotTo(CFrame.new(pad + layout.cframe.LookVector * 40 + Vector3.new(0, 4, 0)))
			Movement.reset(p)
			profile.collector.stored = 50
			local okC, whyC = Exhibit.handle(p, "collect")
			t.expect(okC).toBe(false)
			t.expect(whyC).toBe("too far")
			t.expect(profile.collector.stored).toBe(50)
			t.expect(profile.coins).toBe(coinsBefore)
			-- audit A5: a teleport to the pad (the root moved, the movement check fails) is refused as
			-- "moved" with nothing paid; the remote and the pad touch measure from Movement.check, not
			-- from the replicated root (no yield between the move and the call: the 5 Hz sampler)
			Movement.reset(p, 0)
			character:PivotTo(CFrame.new(pad + Vector3.new(0, 4, 0)))
			local okT, whyT = Exhibit.handle(p, "collect")
			t.expect(`teleport {okT} {whyT}`).toBe("teleport false moved")
			t.expect(profile.collector.stored).toBe(50)
			t.expect(profile.coins).toBe(coinsBefore)
			local okA = Exhibit.atBase(p)
			t.expect(`pad touch after a teleport {okA}`).toBe("pad touch after a teleport false")
			-- standing at the pad after a server move (the track restarts there) it pays
			Movement.reset(p)
			t.expect((Exhibit.handle(p, "collect"))).toBe(true)
			t.expect(profile.coins).toBe(coinsBefore + 50)
			character:PivotTo(home)
			Movement.reset(p)
			profile.coins = coinsBefore
			t.expect(HttpService:JSONEncode(profile.exhibit)).toBe(before)
			t.expect(profile.coins).toBe(coinsBefore)
			-- take off and Best pets put the strongest back
			t.expect((Exhibit.handle(p, "remove", nil, 3))).toBe(true)
			t.expect(profile.exhibit["3"]).toBe(nil)
			t.expect((Exhibit.handle(p, "auto"))).toBe(true)
			t.expect(ExhibitLogic.slotOf(profile.exhibit, four.id) ~= nil).toBe(true)
		end)
		profile.pets = saved.pets
		table.clear(profile.exhibit)
		for k, v in saved.exhibit do
			profile.exhibit[k] = v
		end
		profile.collector = saved.collector
		profile.coins = saved.coins
		profile.stats = saved.stats
		profile.album = saved.album
		if not Exhibit.baseIndex(p) then
			Exhibit.assign(p)
		end
		Sync.petsFull(p)
		Sync.markDirty(p)
		Exhibit.refresh(p)
		if not ok then
			error(err, 0)
		end
	end)

	-- B68 D8 (the phone audit: the pen's focus card sat behind the HUD chips)
	t.test("B68 D8 the pen focus card moves down under the HUD band, never off the screen", function()
		local gap = ExhibitLogic.CARD_GAP
		t.expect(gap).toBe(12)
		-- under the band: down to one gap below it (Galaxy A06 viewport 705 x 338, band at 94)
		t.expect(ExhibitLogic.cardDrop(40, 100, 94, 338)).toBe(94 + gap - 40)
		-- already clear, or no band: stays
		t.expect(ExhibitLogic.cardDrop(94 + gap, 100, 94, 338)).toBe(0)
		t.expect(ExhibitLogic.cardDrop(150, 100, 94, 338)).toBe(0)
		t.expect(ExhibitLogic.cardDrop(-30, 100, 0, 338)).toBe(0)
		-- never past the bottom edge less a gap
		local d = ExhibitLogic.cardDrop(150, 100, 280, 338)
		t.expect(d).toBe(338 - gap - 250)
		t.expect(150 + d + 100 <= 338 - gap).toBe(true)
		-- a card already at the bottom does not move up or down
		t.expect(ExhibitLogic.cardDrop(240, 100, 300, 338)).toBe(0)
		-- every frame: the moved card is clear of the band (or at its lowest), inside the screen
		for _, f in { { 338, 94 }, { 381, 94 }, { 316, 94 }, { 541, 106 }, { 710, 120 } } do
			local viewH, band = f[1], f[2]
			for top = -100, viewH, 7 do
				local drop = ExhibitLogic.cardDrop(top, 100, band, viewH)
				t.expect(drop >= 0).toBe(true)
				local y = top + drop
				local ok = y >= band + gap - 1e-6 or y + 100 >= viewH - gap - 1e-6
				t.expect(`{viewH} top {top}: {ok}`).toBe(`{viewH} top {top}: true`)
			end
		end
	end)
end
