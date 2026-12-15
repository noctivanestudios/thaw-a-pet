--!strict
-- TRD-02-AC1 and QLT-03-AC1 (pure half): the durable trade commit (Data/TradeJournal) over a mock
-- store. Each profile has a stored copy (what the last successful save wrote) and a live copy; a crash
-- drops every live copy and the server, then both players load again (TradeJournal.recover on the
-- stored copies, with the same ledger). The failure-injection matrix: a crash after every step, a
-- pendingTrade save that fails or throws, a player who leaves at each step, a ledger that already says
-- aborted (a reload won the race), an unknown ledger answer, a pet already moved, a full collection,
-- a step-4 save that fails, double apply and a second recovery; Codex audit 2026-12-09: the trade index
-- written before the ledger and a failed index write (M1), the stats.trades watermark (H1). After each
-- case every pet has exactly
-- one owner, nothing is duplicated or lost, both pendingTrade fields are empty, followers and exhibit
-- slots only name owned pets, and the Spark grade of every traded pet is unchanged.
-- Runs offline: lune run tools/sim/run_specs.luau TradeJournal.spec

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local PetsConfig = require(Shared.Config.Pets) :: any
local TradeJournal =
	require(ServerScriptService:WaitForChild("Server"):WaitForChild("Data"):WaitForChild("TradeJournal")) :: any

local SP = PetsConfig.list[1].id
local SP2 = PetsConfig.list[2].id
local SP3 = PetsConfig.list[3].id
local A, B = 101, 202
local CAP = 500

local function deepCopy(v: any): any
	if type(v) ~= "table" then
		return v
	end
	local c = {}
	for k, x in v do
		c[k] = deepCopy(x)
	end
	return c
end

local function rec(id: string, sp: string, sk: number, extra: { [string]: any }?): any
	local r =
		{ id = id, sp = sp, sz = 1.2, va = "normal", stars = 1, sk = sk, lk = false, bd = false, src = "thaw", at = 1 }
	for k, v in (extra or {}) :: { [string]: any } do
		r[k] = v
	end
	return r
end

-- A: a1 (S, following), a2 (D, on show slot 1), a3 (kept, on show slot 2). B: b1 (A grade, with a
-- nickname), b2 (kept).
local function freshProfiles(): (any, any)
	local pa = {
		pets = {
			a1 = rec("a1", SP, 8),
			a2 = rec("a2", SP2, 2),
			a3 = rec("a3", SP, 5),
		},
		exhibit = { ["1"] = "a2", ["2"] = "a3" },
		followers = { "a1" },
		followSlots = 1,
		album = { [SP] = { d = true, v = { base = true }, b = 8 }, [SP2] = { d = true, v = { base = true }, b = 2 } },
		stats = { trades = 0 },
		tradeHistory = {},
		pendingTrade = "",
	}
	local pb = {
		pets = {
			b1 = rec("b1", SP3, 7, { nk = "Bobby" }),
			b2 = rec("b2", SP, 4),
		},
		exhibit = { ["1"] = "b1" },
		followers = {},
		followSlots = 1,
		album = { [SP3] = { d = true, v = { base = true }, b = 7 }, [SP] = { d = true, v = { base = true }, b = 4 } },
		stats = { trades = 0 },
		tradeHistory = {},
		pendingTrade = "",
	}
	return pa, pb
end

local function discover(profile: any, r: any): boolean
	local e = profile.album[r.sp]
	if not e then
		profile.album[r.sp] = { d = true, v = { base = true } }
		return true
	end
	return false
end

type Faults = {
	crashAt: string?, -- a step name: the server dies there
	failPending: { [number]: boolean }?, -- the pendingTrade save of this user fails (false)
	throwPending: { [number]: boolean }?, -- ... or throws
	leaveAt: { [string]: number }?, -- step name -> userId who leaves (session released, saved) there
	leaveInSave: number?, -- this user leaves while the pendingTrade saves run (released, saved)
	ledgerFirst: string?, -- "aborted": a reload elsewhere wrote the abort before step 3
	ledgerUnknown: boolean?, -- step 3's store calls all fail
	failLaterSaves: { [number]: boolean }?, -- step 4's saves of this user fail
	lowBudget: boolean?, -- the DataStore request budget is too low for a commit (M2)
	indexFail: number?, -- the trade index write of this user fails (Codex audit 2026-12-09 M1)
	duringSave: ((w: World) -> ())?, -- runs while the pendingTrade saves yield (M3, L6)
}

type World = {
	stored: { [number]: any },
	live: { [number]: any },
	ledger: { [string]: any },
	writes: number,
	index: { [number]: { [string]: string } }, -- userId -> trade id -> state (the T_<UserId> index)
	order: { string }, -- "index:<userId>" and "ledger" in the order they were written (M1)
}

local function newWorld(): World
	local pa, pb = freshProfiles()
	return {
		stored = { [A] = deepCopy(pa), [B] = deepCopy(pb) },
		live = { [A] = pa, [B] = pb },
		ledger = {},
		writes = 0,
		index = {},
		order = {},
	}
end

local function decideIn(w: World, id: string, proposed: any): (string?, any?)
	local key = TradeJournal.key(id)
	local old = w.ledger[key]
	if old == nil then
		w.ledger[key] = deepCopy(proposed)
		w.writes += 1
		table.insert(w.order, "ledger")
		return proposed.state, deepCopy(proposed)
	end
	return old.state, deepCopy(old)
end

-- A player leaves: their session ends and saves what it holds (ProfileStore EndSession).
local function leave(w: World, userId: number)
	local p = w.live[userId]
	if p then
		w.stored[userId] = deepCopy(p)
		w.live[userId] = nil
	end
end

local function envFor(w: World, f: Faults): any
	return {
		profile = function(userId: number): any?
			return w.live[userId]
		end,
		savePending = function(userIds: { number }, _id: string): { [number]: boolean }
			local out = {}
			if f.duringSave then
				f.duringSave(w)
			end
			for _, uid in userIds do
				if f.leaveInSave == uid then
					leave(w, uid) -- the release save still writes pendingTrade
				end
				if f.throwPending and f.throwPending[uid] then
					error("save threw")
				end
				local p = w.live[uid]
				if p and not (f.failPending and f.failPending[uid]) then
					w.stored[uid] = deepCopy(p)
					out[uid] = true
				else
					out[uid] = false
				end
			end
			return out
		end,
		decide = function(id: string, proposed: any): (string?, any?)
			if f.ledgerUnknown then
				return nil, nil
			end
			if f.ledgerFirst then
				decideIn(w, id, TradeJournal.aborted(id, 1))
			end
			return decideIn(w, id, proposed)
		end,
		save = function(userId: number)
			local p = w.live[userId]
			if p and not (f.failLaterSaves and f.failLaterSaves[userId]) then
				w.stored[userId] = deepCopy(p)
			end
		end,
		discover = discover,
		step = function(name: string)
			if f.leaveAt and f.leaveAt[name] then
				leave(w, f.leaveAt[name])
			end
			if f.crashAt == name then
				error("crash after " .. name, 0)
			end
		end,
		now = function(): number
			return 5000
		end,
		cap = CAP,
		budgetOk = function(): boolean
			return not f.lowBudget
		end,
		index = function(userIds: { number }, id: string, _at: number): boolean
			local all = true
			for _, uid in userIds do
				if f.indexFail == uid then
					all = false
				else
					w.index[uid] = w.index[uid] or {}
					w.index[uid][id] = "open"
					table.insert(w.order, `index:{uid}`)
				end
			end
			return all
		end,
	}
end

-- The server dies: live copies are gone; both players load from what was stored.
local function crashAndReload(w: World): { [number]: string }
	w.live = {}
	local what = {}
	for _, uid in { A, B } do
		local p = deepCopy(w.stored[uid])
		local ok, kind = TradeJournal.recover({
			decide = function(id: string, proposed: any): (string?, any?)
				return decideIn(w, id, proposed)
			end,
			discover = discover,
			now = function(): number
				return 6000
			end,
		}, p, uid)
		assert(ok, `recover failed for {uid}: {kind}`)
		what[uid] = kind
		w.live[uid] = p
		w.stored[uid] = deepCopy(p)
	end
	return what
end

-- Every pet once; the right owners for the decision; places consistent; grades kept.
local function checkInvariants(t: any, w: World, expectTraded: boolean)
	local owners: { [string]: { number } } = {}
	for _, uid in { A, B } do
		local p = w.live[uid]
		t.expect(p ~= nil).toBe(true)
		t.expect(p.pendingTrade).toBe("")
		for id in p.pets do
			owners[id] = owners[id] or {}
			table.insert(owners[id], uid)
		end
		for _, f in p.followers do
			t.expect(p.pets[f] ~= nil).toBe(true)
		end
		for _, id in p.exhibit do
			t.expect(p.pets[id] ~= nil).toBe(true)
		end
	end
	for _, id in { "a1", "a2", "a3", "b1", "b2" } do
		t.expect(owners[id] and #owners[id]).toBe(1) -- exactly one owner, never lost or duplicated
	end
	local function ownerOf(id: string): number
		return owners[id][1]
	end
	if expectTraded then
		t.expect(ownerOf("a1")).toBe(B)
		t.expect(ownerOf("a2")).toBe(B)
		t.expect(ownerOf("b1")).toBe(A)
		t.expect(w.live[B].pets.a1.sk).toBe(8) -- QLT-03: S stays S
		t.expect(w.live[B].pets.a2.sk).toBe(2) -- D stays D
		t.expect(w.live[A].pets.b1.sk).toBe(7)
		t.expect(w.live[A].pets.b1.nk).toBe(nil) -- rev 50: the nickname stays behind
		t.expect(w.live[A].pets.b1.src).toBe("trade")
		t.expect(#w.live[A].followers).toBe(0) -- a1 left its follow slot
		t.expect(w.live[A].exhibit["1"]).toBe(nil) -- a2's slot stays empty (R40)
		t.expect(w.live[A].exhibit["2"]).toBe("a3")
		t.expect(w.live[B].exhibit["1"]).toBe(nil)
		t.expect(w.live[A].stats.trades).toBe(1)
		t.expect(w.live[B].stats.trades).toBe(1)
		t.expect(#w.live[A].tradeHistory).toBe(1)
		t.expect(#w.live[B].tradeHistory).toBe(1)
		local h = w.live[B].tradeHistory[1]
		t.expect(h.with).toBe(A)
		t.expect(#h.got).toBe(2)
		t.expect(h.got[1].sk).toBe(8) -- the history carries the grade
		t.expect(h.gave[1].sk).toBe(7)
	else
		t.expect(ownerOf("a1")).toBe(A)
		t.expect(ownerOf("a2")).toBe(A)
		t.expect(ownerOf("b1")).toBe(B)
		t.expect(w.live[A].followers[1]).toBe("a1")
		t.expect(w.live[A].exhibit["1"]).toBe("a2")
		t.expect(w.live[B].pets.b1.nk).toBe("Bobby")
		t.expect(w.live[A].stats.trades).toBe(0)
		t.expect(#w.live[B].tradeHistory).toBe(0)
	end
end

local PARTIES = {
	{ userId = A, name = "Alpha", give = { "a1", "a2" } },
	{ userId = B, name = "Beta", give = { "b1" } },
}

local function run(w: World, f: Faults): (boolean, any)
	return pcall(TradeJournal.commit, envFor(w, f), "T1", PARTIES)
end

return function(t: any)
	t.test("SAFE-07 corrupt source never reaches pending saves or ledger decision", function()
		local w = newWorld()
		w.live[A].pets.a1.pv = { o = "legacy", t = 10, h = "bad" }
		local ok, out = run(w, {})
		t.expect(ok).toBe(true)
		t.expect(out.result).toBe("aborted")
		t.expect(w.live[A].pendingTrade).toBe("")
		t.expect(w.live[B].pendingTrade).toBe("")
		t.expect(w.writes).toBe(0)
	end)
	t.test("SAFE-07 malformed provenance stops a decision before any removal", function()
		local w = newWorld()
		run(w, { crashAt = "decided" })
		local pa = deepCopy(w.stored[A])
		local ledger = w.ledger[TradeJournal.key("T1")]
		ledger.b.give[1].pv = { o = "legacy", t = 10, h = "broken" }
		t.expect(TradeJournal.isLedger(ledger)).toBe(false)
		t.expect(TradeJournal.apply(pa, ledger, A, discover) == nil).toBe(true)
		t.expect(pa.pendingTrade).toBe("T1")
		t.expect(pa.pets.a1 ~= nil and pa.pets.a2 ~= nil).toBe(true)
	end)
	t.test("SAFE-04 old pending trade is repaired before the first frame", function()
		local w = newWorld()
		run(w, { crashAt = "decided" })
		local pa = deepCopy(w.stored[A])
		local ledger = w.ledger[TradeJournal.key("T1")]
		local card = ledger.b.give[1]
		card.sz = 9
		card.stars = 7
		card.pv = nil
		local res = TradeJournal.apply(pa, ledger, A, discover)
		t.expect(res ~= nil).toBe(true)
		local pet = pa.pets[card.id]
		t.expect(pet.sz).toBe(1)
		t.expect(pet.stars).toBe(1)
		t.expect(pet.fz.r).toBe("invalid")
		t.expect(pet.pv.h).toBe(1)
		t.expect(pet.pv.tr[1]).toBe("T1")
	end)
	t.test("TRD-02 no fault: committed, both applied, one ledger write, a second recovery is a no-op", function()
		local w = newWorld()
		local ok, outcome = run(w, {})
		t.expect(ok).toBe(true)
		t.expect(outcome.result).toBe("done")
		t.expect(w.writes).toBe(1)
		checkInvariants(t, w, true)
		local what = crashAndReload(w)
		t.expect(what[A]).toBe("none")
		t.expect(what[B]).toBe("none")
		checkInvariants(t, w, true)
	end)

	-- TRD-02-AC1: a crash after each step (2: pendingTrade saved; 3: decided; 4: one side applied)
	local CRASHES: { { step: string, traded: boolean } } = {
		{ step = "checked", traded = false },
		{ step = "indexed", traded = false }, -- after the index write (M1), before step 2
		{ step = "pendingSet", traded = false },
		{ step = "pendingSaved", traded = false }, -- after step 2
		{ step = "decided", traded = true }, -- after step 3
		{ step = "applied1", traded = true }, -- after step 4 for one side
		{ step = "applied2", traded = true },
	}
	for _, c in CRASHES do
		t.test(`TRD-02-AC1 crash after {c.step}: one owner per pet on reload`, function()
			local w = newWorld()
			local ok, err = run(w, { crashAt = c.step })
			t.expect(ok).toBe(false)
			t.expect(err).toBe("crash after " .. c.step)
			crashAndReload(w)
			checkInvariants(t, w, c.traded)
			-- a second load changes nothing (idempotent)
			crashAndReload(w)
			checkInvariants(t, w, c.traded)
		end)
	end

	t.test("a pendingTrade save that fails or throws aborts; nothing moves", function()
		for _, f in { { failPending = { [B] = true } }, { throwPending = { [A] = true } } } :: { Faults } do
			local w = newWorld()
			local ok, outcome = run(w, f)
			if ok then
				t.expect(outcome.result).toBe("aborted")
				t.expect(outcome.reason).toBe("save")
				-- the live session cleared pendingTrade; the stored copy may still hold it
				t.expect(w.live[A].pendingTrade).toBe("")
				t.expect(w.live[B].pendingTrade).toBe("")
			end
			crashAndReload(w)
			checkInvariants(t, w, false)
			t.expect(w.ledger[TradeJournal.key("T1")] == nil or w.ledger[TradeJournal.key("T1")].state == "aborted")
				.toBe(true)
		end
	end)

	t.test("a player who leaves at each step: aborted before the decision, settled at load after it", function()
		local LEAVES: { { at: string, who: number, traded: boolean } } = {
			{ at = "checked", who = B, traded = false },
			{ at = "pendingSet", who = A, traded = false },
			{ at = "pendingSaved", who = B, traded = false },
			{ at = "decided", who = B, traded = true },
			{ at = "applied1", who = B, traded = true },
		}
		for _, l in LEAVES do
			local w = newWorld()
			local ok, outcome = run(w, { leaveAt = { [l.at] = l.who } })
			t.expect(ok).toBe(true)
			t.expect(outcome.result).toBe(if l.traded then "done" else "aborted")
			-- the one who stayed goes on playing; the leaver loads later (here: both reload)
			for _, uid in { A, B } do
				if w.live[uid] then
					w.stored[uid] = deepCopy(w.live[uid])
				end
			end
			crashAndReload(w)
			checkInvariants(t, w, l.traded)
		end
		-- a leave while the pendingTrade saves run: the release save writes pendingTrade, the commit aborts
		local w = newWorld()
		local ok, outcome = run(w, { leaveInSave = B })
		t.expect(ok).toBe(true)
		t.expect(outcome.result).toBe("aborted")
		t.expect(outcome.reason).toBe("left")
		t.expect(w.stored[B].pendingTrade).toBe("T1")
		w.stored[A] = deepCopy(w.live[A])
		local what = crashAndReload(w)
		t.expect(what[B]).toBe("aborted") -- the load writes the abort into the ledger
		t.expect(w.ledger[TradeJournal.key("T1")].state).toBe("aborted")
		checkInvariants(t, w, false)
	end)

	t.test("a ledger that says aborted (a reload won the race) aborts; an unknown answer keeps pendingTrade", function()
		local w = newWorld()
		local ok, outcome = run(w, { ledgerFirst = "aborted" })
		t.expect(ok).toBe(true)
		t.expect(outcome.result).toBe("aborted")
		t.expect(outcome.reason).toBe("ledger")
		crashAndReload(w)
		checkInvariants(t, w, false)

		local w2 = newWorld()
		local ok2, outcome2 = run(w2, { ledgerUnknown = true })
		t.expect(ok2).toBe(true)
		t.expect(outcome2.result).toBe("unknown")
		t.expect(w2.live[A].pendingTrade).toBe("T1") -- kept until the ledger answers
		t.expect(w2.live[B].pendingTrade).toBe("T1")
		-- the next load cannot read the ledger either: it must refuse (the player is kicked, R17)
		local okLoad, what = TradeJournal.recover({
			decide = function(): (string?, any?)
				return nil, nil
			end,
			discover = discover,
			now = function(): number
				return 1
			end,
		}, deepCopy(w2.stored[A]), A)
		t.expect(okLoad).toBe(false)
		t.expect(what).toBe("ledger unknown")
		-- with the store back, the load decides (nothing was written: aborted)
		crashAndReload(w2)
		checkInvariants(t, w2, false)
	end)

	t.test("a pet already moved, a forged party or a full collection abort at step 1", function()
		local w = newWorld()
		w.live[A].pets.a2 = nil
		w.live[A].exhibit["1"] = nil
		local ok, outcome = run(w, {})
		t.expect(ok).toBe(true)
		t.expect(outcome.result).toBe("aborted")
		t.expect(outcome.reason).toBe("changed")
		t.expect(w.live[A].pendingTrade).toBe("")
		t.expect(w.writes).toBe(0)

		local w2 = newWorld()
		w2.live[A].pets.a1.lk = true -- locked after it was offered
		local _, o2 = run(w2, {})
		t.expect(o2.reason).toBe("changed")

		local w3 = newWorld()
		local forged = {
			{ userId = A, name = "Alpha", give = { "b2" } }, -- B's pet named on A's side
			{ userId = B, name = "Beta", give = {} },
		}
		local _, o3 = pcall(TradeJournal.commit, envFor(w3, {}), "T1", forged)
		t.expect(o3.reason).toBe("changed")

		local w4 = newWorld()
		for i = 1, CAP - 2 do
			w4.live[A].pets[`f{i}`] = rec(`f{i}`, SP, 5)
		end
		local _, o4 = run(w4, {}) -- A: 501 pets now, gives 2, gets 1 = 500: fits
		t.expect(o4.result).toBe("done")
		local w5 = newWorld()
		for i = 1, CAP - 2 do
			w5.live[B].pets[`f{i}`] = rec(`f{i}`, SP, 5)
		end
		local _, o5 = run(w5, {}) -- B: 500 pets, gives 1, gets 2 = 501
		t.expect(o5.result).toBe("aborted")
		t.expect(o5.reason).toBe("full")

		local w6 = newWorld()
		w6.live[B].pendingTrade = "OLD"
		local _, o6 = run(w6, {})
		t.expect(o6.reason).toBe("busy")
	end)

	t.test("a step-4 save that fails, then a crash: the load applies the side that was not saved", function()
		local w = newWorld()
		local ok, outcome = run(w, { failLaterSaves = { [A] = true } })
		t.expect(ok).toBe(true)
		t.expect(outcome.result).toBe("done")
		t.expect(w.stored[A].pendingTrade).toBe("T1") -- the applied state never reached the store
		local what = crashAndReload(w)
		t.expect(what[A]).toBe("applied")
		t.expect(what[B]).toBe("none")
		checkInvariants(t, w, true)
	end)

	t.test("BST-09 traded fairies unlock their entries without awarding the chase title", function()
		local Titles = require(Shared.Config.Titles) :: any
		local TitleLogic = require(Shared.Logic.TitleLogic) :: any
		for _, id in { "moon_maid", "cloud_courier", "aurora_princess", "sir_briar" } do
			t.expect(PetsConfig.listed(id).id).toBe(id)
			local w = newWorld()
			w.live[B].pets.b1.sp = id
			run(w, { crashAt = "decided" })
			local pa = deepCopy(w.stored[A])
			local ledger = w.ledger[TradeJournal.key("T1")]
			local first = TradeJournal.apply(pa, ledger, A, discover)
			t.expect(#first.added).toBe(1)
			t.expect(pa.pets.b1.sp).toBe(id)
			t.expect(pa.album[id].d).toBe(true)
			t.expect(pa.stats.fairyCatches or 0).toBe(0)
			t.expect(TitleLogic.earned(pa, Titles.byId.sheWasAFairy)).toBe(false)
		end
	end)

	t.test("apply twice, apply to a stranger, apply an aborted ledger: nothing doubles", function()
		local w = newWorld()
		run(w, { crashAt = "decided" })
		local ledger = w.ledger[TradeJournal.key("T1")]
		local pa = deepCopy(w.stored[A])
		local first = TradeJournal.apply(pa, ledger, A, discover)
		t.expect(first ~= nil).toBe(true)
		t.expect(#first.added).toBe(1)
		t.expect(#first.removed).toBe(2)
		t.expect(first.followerLeft).toBe(true)
		t.expect(TradeJournal.apply(pa, ledger, A, discover)).toBe(nil) -- pendingTrade cleared
		pa.pendingTrade = "T1" -- even with pendingTrade put back, uids keep it single
		local again = TradeJournal.apply(pa, ledger, A, discover)
		t.expect(#again.added).toBe(0)
		t.expect(#again.removed).toBe(0)
		local n = 0
		for _ in pa.pets do
			n += 1
		end
		t.expect(n).toBe(2) -- a3 + b1
		local stranger = deepCopy(w.stored[A])
		t.expect(TradeJournal.apply(stranger, ledger, 999, discover)).toBe(nil)
		t.expect(TradeJournal.apply(deepCopy(w.stored[A]), TradeJournal.aborted("T1", 1), A, discover)).toBe(nil)
		-- a received species new to the player is discovered (Bestiary) and its best grade noted
		t.expect(pa.album[SP3] ~= nil).toBe(true)
		t.expect(pa.album[SP3].b).toBe(7)
	end)

	t.test("recover: a committed ledger this user is not part of is cleared; an unreadable one refuses", function()
		local w = newWorld()
		run(w, { crashAt = "decided" })
		local stranger = deepCopy(w.stored[A])
		local ok, what = TradeJournal.recover({
			decide = function(id: string, proposed: any): (string?, any?)
				return decideIn(w, id, proposed)
			end,
			discover = discover,
			now = function(): number
				return 1
			end,
		}, stranger, 999)
		t.expect(ok).toBe(true)
		t.expect(what).toBe("foreign")
		t.expect(stranger.pendingTrade).toBe("")
		local bad = deepCopy(w.stored[A])
		local ok2, what2 = TradeJournal.recover({
			decide = function(): (string?, any?)
				return "committed", { id = "T1", state = "committed" }
			end,
			discover = discover,
			now = function(): number
				return 1
			end,
		}, bad, A)
		t.expect(ok2).toBe(false)
		t.expect(what2).toBe("ledger unreadable")
	end)

	local voucherParties: { { userId: number, name: string, give: { string }, vouchers: { [string]: number } } } = {
		{ userId = A, name = "A", give = { "a1" }, vouchers = { vip = 2 } },
		{ userId = B, name = "B", give = {}, vouchers = { heatRush = 1 } },
	}

	local function voucherWorld(): World
		local w = newWorld()
		w.live[A].vouchers = { vip = 4 }
		w.live[A].earnedItems = { heatRush = 7 }
		w.live[A].earnedStats = { got = { heatRush = 9 }, used = { heatRush = 2 } }
		w.live[A].voucherHolds = { { t = "vip", n = 1, u = 6000 } }
		w.live[B].vouchers = { heatRush = 1 }
		w.live[B].earnedItems = { heatRush = 3 }
		w.live[B].earnedStats = { got = { heatRush = 3 }, used = {} }
		w.live[B].voucherHolds = {}
		w.stored[A], w.stored[B] = deepCopy(w.live[A]), deepCopy(w.live[B])
		return w
	end

	local function expectVoucherTrade(w: World)
		local ledger = w.ledger[TradeJournal.key("T1")]
		t.expect(ledger.v).toBe(2)
		t.expect(ledger.state).toBe("committed")
		t.expect(ledger.a.vo).toBe("paid")
		t.expect(ledger.a.vg.vip).toBe(2)
		t.expect(ledger.b.vo).toBe("paid")
		t.expect(ledger.b.vg.heatRush).toBe(1)
		local a, b = w.live[A], w.live[B]
		t.expect(a.pendingTrade).toBe("")
		t.expect(b.pendingTrade).toBe("")
		t.expect(a.voucherHolds[1].n).toBe(1)
		t.expect(a.earnedItems.heatRush).toBe(7)
		t.expect(a.earnedItems.vip).toBe(nil)
		t.expect(a.earnedStats.got.heatRush).toBe(9)
		t.expect(a.earnedStats.used.heatRush).toBe(2)
		t.expect(a.earnedStats.given).toBe(nil)
		t.expect(b.earnedItems.heatRush).toBe(3)
		t.expect(b.earnedItems.vip).toBe(nil)
		t.expect(b.earnedStats.got.heatRush).toBe(3)
		t.expect(b.earnedStats.got.vip).toBe(nil)
		t.expect(b.earnedStats.used.heatRush).toBe(nil)
		t.expect(b.earnedStats.given).toBe(nil)
		t.expect(a.vouchers.vip).toBe(2)
		t.expect(a.vouchers.heatRush).toBe(1)
		t.expect(b.vouchers.vip).toBe(2)
		t.expect(b.vouchers.heatRush).toBe(nil)
		t.expect(a.pets.a1).toBe(nil)
		t.expect(b.pets.a1 ~= nil).toBe(true)
		t.expect(a.voucherStats.given.vip).toBe(2)
		t.expect(a.voucherStats.got.heatRush).toBe(1)
		t.expect(b.voucherStats.got.vip).toBe(2)
		t.expect(b.voucherStats.given.heatRush).toBe(1)
		t.expect(#a.tradeHistory).toBe(1)
		t.expect(#b.tradeHistory).toBe(1)
		t.expect(a.tradeHistory[1].vo).toBe("paid")
		t.expect(a.tradeHistory[1].gaveVouchers.vip).toBe(2)
		t.expect(a.tradeHistory[1].gotVouchers.heatRush).toBe(1)
		t.expect(b.tradeHistory[1].vo).toBe("paid")
		t.expect(b.tradeHistory[1].gaveVouchers.heatRush).toBe(1)
		t.expect(b.tradeHistory[1].gotVouchers.vip).toBe(2)
	end

	t.test("R48: a mixed v2 trade settles paid stacks and history exactly once across crashes", function()
		for _, step in { "pendingSaved", "decided", "applied1", "applied2" } do
			local w = voucherWorld()
			local ok, err = pcall(TradeJournal.commit, envFor(w, { crashAt = step }), "T1", voucherParties)
			t.expect(ok).toBe(false)
			t.expect(err).toBe("crash after " .. step)
			crashAndReload(w)
			if step == "pendingSaved" then
				t.expect(w.ledger[TradeJournal.key("T1")].state).toBe("aborted")
				t.expect(w.live[A].pendingTrade).toBe("")
				t.expect(w.live[B].pendingTrade).toBe("")
				t.expect(w.live[A].vouchers.vip).toBe(4)
				t.expect(w.live[B].vouchers.heatRush).toBe(1)
			else
				expectVoucherTrade(w)
				local ledger = w.ledger[TradeJournal.key("T1")]
				t.expect(TradeJournal.apply(w.live[A], ledger, A, discover)).toBe(nil)
				t.expect(TradeJournal.apply(w.live[B], ledger, B, discover)).toBe(nil)
				expectVoucherTrade(w)
			end
		end
	end)

	t.test("R48: a participant who leaves after the decision applies vouchers on reload", function()
		local w = voucherWorld()
		local outcome = TradeJournal.commit(envFor(w, { leaveAt = { decided = B } }), "T1", voucherParties)
		t.expect(outcome.result).toBe("done")
		t.expect(outcome.applied[A] ~= nil).toBe(true)
		t.expect(outcome.applied[B]).toBe(nil)
		t.expect(w.live[B]).toBe(nil)
		t.expect(w.stored[B].pendingTrade).toBe("T1")
		t.expect(w.stored[B].vouchers.heatRush).toBe(1)
		local what = crashAndReload(w)
		t.expect(what[A]).toBe("none")
		t.expect(what[B]).toBe("applied")
		expectVoucherTrade(w)
	end)

	t.test("R48: known pending voucher receipts block trades, unknown grants are preserved", function()
		local w = voucherWorld()
		w.live[B].pendingGrants = { known = { k = "coinsL", at = 4999 }, unknown = { k = "legacyOffer", at = 10 } }
		local waiting = TradeJournal.commit(envFor(w, {}), "T1", voucherParties)
		t.expect(waiting.result).toBe("aborted")
		t.expect(waiting.reason).toBe("grant waiting")
		t.expect(w.writes).toBe(0)
		t.expect(w.live[B].pendingGrants.known.k).toBe("coinsL")

		w.live[B].pendingGrants.known = nil
		local outcome = TradeJournal.commit(envFor(w, {}), "T1", voucherParties)
		t.expect(outcome.result).toBe("done")
		t.expect(w.live[B].pendingGrants.unknown.k).toBe("legacyOffer")
		t.expect(w.stored[B].pendingGrants.unknown.at).toBe(10)
		expectVoucherTrade(w)
	end)

	t.test("R48: repeat capacity, policy and grant checks after pending saves", function()
		for _, action in { "room", "policy", "grants", "festival save", "paused" } do
			local w = newWorld()
			w.live[A].vouchers = { vip = 2 }
			w.live[B].vouchers = { vip = 997 }
			w.live[A].voucherHolds, w.live[B].voucherHolds = {}, {}
			local policy = true
			local festivalSaving = false
			local paused = false
			local env = envFor(w, {
				duringSave = function(current: World)
					if action == "room" then
						current.live[B].vouchers.vip += 1
					elseif action == "policy" then
						policy = false
					elseif action == "festival save" then
						festivalSaving = true
					elseif action == "paused" then
						paused = true
					else
						current.live[B].pendingGrants = { receipt = { k = "vip", at = 5000 } }
					end
				end,
			})
			env.voucherPause = function()
				return if paused then "paused" else nil
			end
			env.voucherSettled = function(userId: number)
				return userId ~= B or not festivalSaving
			end
			env.voucherAllowed = function()
				return policy
			end
			local parties: { any } = {
				{ userId = A, name = "A", give = {}, vouchers = { vip = 2 } },
				{ userId = B, name = "B", give = {} },
			}
			local result = TradeJournal.commit(env, "T1", parties)
			local reason = if action == "room"
				then "their vouchers full"
				elseif action == "policy" then "voucher policy"
				elseif action == "grants" then "grant waiting"
				elseif action == "paused" then "paused"
				else "busy"
			t.expect(result.result).toBe("aborted")
			t.expect(result.reason).toBe(reason)
			t.expect(w.live[A].vouchers.vip).toBe(2)
			t.expect(w.live[A].pendingTrade).toBe("")
			t.expect(w.live[B].pendingTrade).toBe("")
		end
	end)

	t.test("R48: v1 replays without voucher effects and the admin revert guard detects mixed v2 ledgers", function()
		local w = newWorld()
		run(w, { crashAt = "decided" })
		local pa = deepCopy(w.stored[A])
		local ledger = deepCopy(w.ledger[TradeJournal.key("T1")])
		t.expect(TradeJournal.hasVouchers(ledger)).toBe(false)
		ledger.v = 1
		ledger.a.vg, ledger.a.vo, ledger.b.vg, ledger.b.vo = nil, nil, nil, nil
		t.expect(TradeJournal.isLedger(ledger)).toBe(true)
		t.expect(TradeJournal.hasVouchers(ledger)).toBe(false)
		t.expect(TradeJournal.apply(pa, ledger, A, discover) ~= nil).toBe(true)
		t.expect(pa.vouchers).toBe(nil)
		ledger.v = 2
		ledger.a.vo, ledger.b.vo = "paid", "paid"
		ledger.a.vg, ledger.b.vg = {}, { retiredType = 3 }
		t.expect(TradeJournal.isLedger(ledger)).toBe(true)
		t.expect(TradeJournal.hasVouchers(ledger)).toBe(true)
		local v2 = TradeJournal.apply(deepCopy(w.stored[A]), ledger, A, discover)
		t.expect(v2.entry.gotVouchers.retiredType).toBe(3)
		ledger.b.vo = "earned"
		t.expect(TradeJournal.isLedger(ledger)).toBe(false)
	end)

	-- Security audit 2026-12-04 (docs/reviews/2026-12-04-trade-security-audit.md) -------------------

	t.test("audit M2: a low DataStore budget aborts busy before pendingTrade is set; nothing written", function()
		local w = newWorld()
		local ok, outcome = run(w, { lowBudget = true })
		t.expect(ok).toBe(true)
		t.expect(outcome.result).toBe("aborted")
		t.expect(outcome.reason).toBe("busy")
		t.expect(w.writes).toBe(0)
		t.expect(w.live[A].pendingTrade).toBe("")
		t.expect(w.stored[A].pendingTrade).toBe("")
		checkInvariants(t, w, false)
	end)

	t.test("audit M3: a given pet that leaves during the pending save aborts 'changed' before the decision", function()
		for _, how in { "removed", "locked", "bound" } do
			local w = newWorld()
			local ok, outcome = run(w, {
				duringSave = function(world: World)
					local p = world.live[A]
					if how == "removed" then
						p.pets.a2 = nil -- a remover that skipped the lock (QA, support, a future path)
						p.exhibit["1"] = nil
					elseif how == "locked" then
						p.pets.a2.lk = true
					else
						p.pets.a2.bd = true
					end
				end,
			})
			t.expect(`{how}:{ok}`).toBe(`{how}:true`)
			t.expect(`{how}:{outcome.result}:{outcome.reason}`).toBe(`{how}:aborted:changed`)
			t.expect(w.writes).toBe(0)
			t.expect(w.live[A].pendingTrade).toBe("")
			t.expect(w.live[B].pets.a1).toBe(nil) -- nothing was granted
			t.expect(w.live[B].pets.b1 ~= nil).toBe(true)
		end
	end)

	t.test("audit L6: a collection filled during the pending save aborts 'full' before the decision", function()
		local w = newWorld()
		local ok, outcome = run(w, {
			duringSave = function(world: World)
				local p = world.live[B] -- B gets 2 and gives 1: at CAP - 1 it no longer fits
				local n = 0
				for _ in p.pets do
					n += 1
				end
				for i = n + 1, CAP do
					p.pets[`fill{i}`] = rec(`fill{i}`, SP, 5)
				end
			end,
		})
		t.expect(ok).toBe(true)
		t.expect(outcome.result).toBe("aborted")
		t.expect(outcome.reason).toBe("full")
		t.expect(w.writes).toBe(0)
		t.expect(w.live[A].pets.a1 ~= nil).toBe(true)
	end)

	t.test(
		"audit M3: apply reports a give that is already gone (the caller alerts); the other side still receives",
		function()
			local w = newWorld()
			run(w, { crashAt = "decided" }) -- committed, nothing applied
			local pa = deepCopy(w.stored[A])
			pa.pets.a2 = nil -- gone behind the lock between the decision and the apply
			local ledger = w.ledger[TradeJournal.key("T1")]
			local res = TradeJournal.apply(pa, ledger, A, discover)
			t.expect(res ~= nil).toBe(true)
			t.expect(#res.missing).toBe(1)
			t.expect(res.missing[1]).toBe("a2")
			t.expect(#res.removed).toBe(1)
			local pb = deepCopy(w.stored[B])
			local resB = TradeJournal.apply(pb, ledger, B, discover)
			t.expect(#resB.missing).toBe(0)
			t.expect(pb.pets.a2 ~= nil).toBe(true)
		end
	)

	t.test(
		"audit M2: the ledger record stays compact (6 + 6 pets under 4 KB: the rebuild fields and rev 164's audit fields)",
		function()
			local w = newWorld()
			run(w, {})
			local ledger = w.ledger[TradeJournal.key("T1")]
			local allowed = { id = true, sp = true, sz = true, va = true, stars = true, sk = true, zn = true }
			-- spec rev 164 (ANL-02): the pet's source, obtained time, rarity and income at the trade
			for _, k in { "src", "ot", "ra", "inc", "pv" } do
				allowed[k] = true
			end
			for _, side in { ledger.a, ledger.b } do
				for _, card in side.give do
					for k in card do
						t.expect(`{k}:{allowed[k] == true}`).toBe(`{k}:true`)
					end
				end
			end
			-- a rough JSON size of the largest record: 12 cards with 40-byte uids and 20-char names
			local function size(v: any): number
				if type(v) == "table" then
					local n = 2
					for k, x in v do
						n += #tostring(k) + 4 + size(x)
					end
					return n
				end
				return #tostring(v) + 2
			end
			local big = deepCopy(ledger)
			for _, side in { big.a, big.b } do
				side.n = string.rep("N", 20)
				side.un = string.rep("U", 20)
				side.give = {}
				for _ = 1, 6 do
					table.insert(side.give, {
						id = string.rep("x", 40),
						sp = "a_long_species_id",
						sz = 1.234567,
						va = "crystal",
						stars = 5,
						sk = 9,
						zn = "frost_hollow",
						src = "starfall",
						ot = 1800000000,
						ra = "legendary",
						inc = 123456.78,
					})
				end
			end
			-- spec rev 164: where it was decided, and an admin revert's admin and reason
			big.m = {
				job = string.rep("j", 36),
				place = 91425961797923,
				ch = "prod",
				admin = 12094198501,
				adminName = string.rep("A", 20),
				reason = string.rep("r", 200),
				revert = string.rep("x", 36),
			}
			t.expect(size(big) < 4096).toBe(true)
			-- SAFE-07 adds at most 320 bytes per card to the existing payload.
			for _, side in { big.a, big.b } do
				for _, card in side.give do
					card.pv = string.rep("x", 320)
				end
			end
			t.expect(size(big) < 8192).toBe(true)
		end
	)

	-- Codex audit 2026-12-09 ----------------------------------------------------------------------------

	t.test("Codex M1: both players' trade index lists the id before the ledger can hold their UserIds", function()
		local w = newWorld()
		local ok, outcome = run(w, {})
		t.expect(ok).toBe(true)
		t.expect(outcome.result).toBe("done")
		t.expect(w.index[A] and w.index[A].T1).toBe("open")
		t.expect(w.index[B] and w.index[B].T1).toBe("open")
		t.expect(table.concat(w.order, ",")).toBe(`index:{A},index:{B},ledger`)
	end)

	t.test("Codex M1: a failed index write aborts 'index' before the decision; nothing moves", function()
		for _, uid in { A, B } do
			local w = newWorld()
			local ok, outcome = run(w, { indexFail = uid })
			t.expect(ok).toBe(true)
			t.expect(`{uid}:{outcome.result}:{outcome.reason}`).toBe(`{uid}:aborted:index`)
			t.expect(w.writes).toBe(0) -- no ledger, so no record holds the UserIds
			t.expect(w.live[A].pendingTrade).toBe("")
			t.expect(w.live[B].pendingTrade).toBe("")
			t.expect(w.stored[A].pendingTrade).toBe("") -- nothing was saved for it either
			checkInvariants(t, w, false)
		end
	end)

	t.test("Codex H1: stats.trades is a durable watermark; a save after a trade counts it", function()
		local w = newWorld()
		local before = deepCopy(w.stored[A]) -- the version a rollback would restore
		run(w, {})
		t.expect(TradeJournal.tradesAfter(before, w.stored[A])).toBe(1)
		t.expect(TradeJournal.tradesAfter(w.stored[A], w.stored[A])).toBe(0)
		t.expect(TradeJournal.tradesAfter(w.stored[A], before)).toBe(0) -- never negative
		-- a crash after the decision: the side applied at its next load counts too
		local w2 = newWorld()
		local before2 = deepCopy(w2.stored[B])
		run(w2, { crashAt = "decided" })
		t.expect(TradeJournal.tradesAfter(before2, w2.stored[B])).toBe(0) -- not applied yet (pendingTrade set)
		crashAndReload(w2)
		t.expect(TradeJournal.tradesAfter(before2, w2.stored[B])).toBe(1)
		-- an old save without the counter (before stats.trades) counts as 0: the check errs safe
		local legacy = deepCopy(before)
		legacy.stats = nil
		t.expect(TradeJournal.tradesAfter(legacy, w.stored[A])).toBe(1)
		t.expect(TradeJournal.tradesAfter(legacy, { stats = { trades = 0 / 0 } })).toBe(0)
	end)
end
