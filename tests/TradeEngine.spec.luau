--!strict
-- TRD-01, TRD-02, QLT-03 engine specs: two real players in one Studio test server (Test > Clients and
-- Servers, 2 players), the real Guard pipelines (Guard.dispatch sends a call exactly as a client's
-- would arrive), ProfileStore (Mock in Studio) and the ledger store. Run inside the live server:
-- ServerStorage.QA:Invoke("runTests", -1, "TradeEngine", -2) (t.skip without two loaded players). The
-- profiles are marked QA (PlayerData.markQA), so every change rolls back when the session ends.
--
-- Failure-injection matrix (engine half; the pure half with a crash after every step is
-- TradeJournal.spec): a leave during the countdown, a crash after the decision and a reload, a
-- pendingTrade save that throws, a ledger outage, a pet that moved during the countdown, a double
-- Confirm and forged ids during the countdown.

local QaTarget = require(script.Parent.QaTarget) :: any
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Server = ServerScriptService:WaitForChild("Server")
local Systems = Server:WaitForChild("Systems")
local PetsConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Pets")) :: any
local TradeLogic = require(ReplicatedStorage.Shared.Logic.TradeLogic) :: any

type Ctx = {
	a: Player,
	b: Player,
	PlayerData: any,
	Trade: any,
	TradeStore: any,
	Pets: any,
	Perks: any,
	Guard: any,
	RateLimit: any,
	Movement: any,
}

local function count(t: { [any]: any }): number
	local n = 0
	for _ in t do
		n += 1
	end
	return n
end

return function(t: any)
	local function setup(): Ctx
		local list = QaTarget.participants()
		if not RunService:IsRunning() or #list < 2 then
			t.skip("needs a Studio test server with 2 players")
		end
		local PlayerData = require(Server:WaitForChild("Data"):WaitForChild("PlayerData")) :: any
		if not PlayerData.USE_MOCK then
			t.skip("needs mock profile and trade stores")
		end
		local a, b = list[1], list[2]
		if not PlayerData.get(a) or not PlayerData.get(b) or not a.Character or not b.Character then
			t.skip("needs two loaded players with characters")
		end
		local ctx: Ctx = {
			a = a,
			b = b,
			PlayerData = PlayerData,
			Trade = require(Systems:WaitForChild("Trade")) :: any,
			TradeStore = require(Server.Data:WaitForChild("TradeStore")) :: any,
			Pets = require(Systems:WaitForChild("Pets")) :: any,
			Perks = require(Systems:WaitForChild("Perks")) :: any,
			Guard = require(Server:WaitForChild("Net"):WaitForChild("Guard")) :: any,
			RateLimit = require(Server.Net:WaitForChild("RateLimit")) :: any,
			Movement = require(Systems:WaitForChild("Movement")) :: any,
		}
		if ctx.Trade.isBusy(a) or ctx.Trade.isBusy(b) then
			t.skip("finish both participants' trades before running the trade tests")
		end
		return ctx
	end

	-- B stands `dist` studs from A (server move; the movement check restarts there).
	local function place(ctx: Ctx, dist: number)
		local ra = (ctx.a.Character :: Model):GetPivot();
		(ctx.b.Character :: Model):PivotTo(ra * CFrame.new(dist, 0, 0))
		ctx.Movement.reset(ctx.b)
		ctx.Movement.reset(ctx.a)
	end

	local function grant(ctx: Ctx, p: Player, sk: number, extra: { [string]: any }?): any
		local rec = ctx.Pets.grant(p, { sp = PetsConfig.list[1].id, sz = 1, va = "normal", sk = sk }, "thaw")
		assert(rec, "grant failed (collection full?)")
		for k, v in (extra or {}) :: { [string]: any } do
			rec[k] = v
		end
		return rec
	end

	local function lastReject(ctx: Ctx, p: Player): string?
		local list = ctx.Trade.rejections(p)
		return list[#list]
	end

	local function waitFor(fn: () -> boolean, timeout: number): boolean
		local deadline = os.clock() + timeout
		while os.clock() < deadline do
			if fn() then
				return true
			end
			task.wait(0.1)
		end
		return fn()
	end

	-- Opens a trade A -> B at 6 studs; returns when both have the session.
	local function open(ctx: Ctx)
		for _, p in { ctx.a, ctx.b } do
			ctx.Trade.clearForTests(p)
			ctx.RateLimit.clear(p)
		end
		place(ctx, 6)
		ctx.Guard.dispatch("TradeInvite", ctx.a, ctx.b.UserId)
		local inv = ctx.Trade.invitesOf(ctx.b)[1]
		assert(inv, `no invite: {lastReject(ctx, ctx.a)}`)
		ctx.Guard.dispatch("TradeRespond", ctx.b, inv.id, true)
		assert(ctx.Trade.sessionOf(ctx.a) ~= nil, `no session: {lastReject(ctx, ctx.b)}`)
	end

	-- The offer version the players' windows show (audit M1: Ready and Confirm send it back).
	local function seen(ctx: Ctx): number
		local s = ctx.Trade.sessionOf(ctx.a)
		return if s then s.offer else 0
	end

	local function readyAndConfirm(ctx: Ctx)
		ctx.Guard.dispatch("TradeReady", ctx.a, true, seen(ctx))
		ctx.Guard.dispatch("TradeReady", ctx.b, true, seen(ctx))
		ctx.Guard.dispatch("TradeConfirm", ctx.a, seen(ctx))
		ctx.Guard.dispatch("TradeConfirm", ctx.b, seen(ctx))
	end

	local function owner(ctx: Ctx, uid: string): { string }
		local out = {}
		for _, p in { ctx.a, ctx.b } do
			local profile = ctx.PlayerData.get(p)
			if profile and profile.pets[uid] then
				table.insert(out, p.Name)
			end
		end
		return out
	end

	-- Several recovery tests deliberately replace both profile tables. QaRewards.begin
	-- only rolls back the original table, so restore the active mock profiles by player.
	local rewardFields = {
		"album",
		"speciesRecords",
		"milestones",
		"bestiaryLevel",
		"tradeHistory",
		"coins",
		"stats",
		"ftue",
		"titles",
		"achievements",
		"style",
		"areas",
		"collector",
		"followers",
		"huddles",
		"boosts",
		"earnedItems",
		"earnedStats",
	}
	type Snap = {
		pets: { [string]: boolean },
		exhibit: { [string]: string },
		rewards: { [string]: any },
		tradeRequests: boolean,
		policy: any,
		stamps: { [string]: any },
	}
	local function snapshot(ctx: Ctx): { [Player]: Snap }
		local out: { [Player]: Snap } = {}
		for _, p in { ctx.a, ctx.b } do
			ctx.PlayerData.markQA(p)
			local profile = ctx.PlayerData.get(p)
			local pets: { [string]: boolean } = {}
			for id in profile.pets do
				pets[id] = true
			end
			local rewards: { [string]: any } = {}
			for _, key in rewardFields do
				rewards[key] = ctx.PlayerData.deepCopy(profile[key])
			end
			out[p] = {
				pets = pets,
				exhibit = table.clone(profile.exhibit),
				rewards = rewards,
				tradeRequests = profile.settings.tradeRequests,
				policy = ctx.Perks.policy(p),
				stamps = p:GetAttributes(),
			}
			profile.settings.tradeRequests = true
			ctx.Trade.clearForTests(p)
			ctx.RateLimit.clear(p)
			ctx.Perks.setPolicyForQA(p, false, true)
		end
		return out
	end

	local function cleanup(ctx: Ctx, snap: { [Player]: Snap })
		ctx.Trade.env.crashAt = nil
		table.clear(ctx.Trade.env.failSave)
		ctx.TradeStore.failNextForQA(0)
		ctx.Trade.env.budget = nil
		for p, s in snap do
			ctx.Trade.clearForTests(p)
			local profile = ctx.PlayerData.get(p)
			if profile then
				local current: { [string]: any } = table.clone(profile.pets)
				for id in current do
					if not s.pets[id] then
						ctx.Pets.remove(p, id)
					end
				end
				profile.pendingTrade = ""
				profile.settings.tradeRequests = s.tradeRequests
			end
			ctx.RateLimit.clear(p)
			ctx.Perks.setPolicyForQA(p, s.policy.restrictedRandom, s.policy.paidTrading)
		end
		-- Drain grant/removal and perk callbacks before restoring album and payouts.
		task.wait()
		local sync = require(Systems.Sync) :: any
		local exhibit = require(Systems.Exhibit) :: any
		local bonuses = require(Systems.Bonuses) :: any
		for p, s in snap do
			local profile = ctx.PlayerData.get(p)
			if profile then
				for _, key in rewardFields do
					profile[key] = s.rewards[key]
				end
				-- The pen retains the slot table by reference.
				table.clear(profile.exhibit)
				for slot, uid in s.exhibit do
					profile.exhibit[slot] = uid
				end
				for name in p:GetAttributes() do
					if name:sub(1, 6) == "FtueT_" then
						p:SetAttribute(name, s.stamps[name])
					end
				end
				exhibit.refresh(p)
				bonuses.recompute(p)
				sync.petsFull(p)
				sync.markDirty(p)
			end
		end
	end

	local function case(name: string, body: (Ctx) -> ())
		t.test(name, function()
			local ctx = setup()
			local snap = snapshot(ctx)
			local ok, err = pcall(function(): boolean
				body(ctx)
				return true
			end)
			cleanup(ctx, snap)
			if not ok then
				error(err, 0)
			end
		end)
	end

	case(
		"TRD-01-AC1 + QLT-03-AC1 engine: a change clears Ready; double confirm swaps, keeps sk, history on both",
		function(ctx: Ctx)
			local a1, a2 = grant(ctx, ctx.a, 8), grant(ctx, ctx.a, 2) -- S and D
			local b1 = grant(ctx, ctx.b, 7)
			local historyA = #ctx.PlayerData.get(ctx.a).tradeHistory
			local tradesB = ctx.PlayerData.get(ctx.b).stats.trades
			local writes = ctx.TradeStore.writes()
			open(ctx)
			ctx.Guard.dispatch("TradeSetOffer", ctx.a, { a1.id, a2.id })
			ctx.Guard.dispatch("TradeSetOffer", ctx.b, { b1.id })
			t.expect(ctx.Pets.isTradeLocked(ctx.a, a1.id)).toBe(true)
			ctx.Guard.dispatch("TradeReady", ctx.a, true, seen(ctx))
			ctx.Guard.dispatch("TradeReady", ctx.b, true, seen(ctx))
			ctx.Guard.dispatch("TradeSetOffer", ctx.a, { a1.id, a2.id, grant(ctx, ctx.a, 5).id })
			local s = ctx.Trade.sessionOf(ctx.a)
			t.expect(s.sides[1].ready).toBe(false)
			t.expect(s.sides[2].ready).toBe(false)
			ctx.Guard.dispatch("TradeSetOffer", ctx.a, { a1.id, a2.id })
			-- the trade window's cards carry the grade (QLT-03: every card)
			local viewB = ctx.Trade.view(ctx.b)
			t.expect(viewB.them.offer[1].sk).toBe(8)
			t.expect(viewB.them.offer[2].sk).toBe(2)
			t.expect(viewB.them.offer[1].nk).toBe(nil)
			readyAndConfirm(ctx)
			ctx.Guard.dispatch("TradeConfirm", ctx.a, seen(ctx)) -- double confirm
			t.expect(s.state).toBe("countdown")
			t.expect(waitFor(function()
				return ctx.Trade.sessionOf(ctx.a) == nil and ctx.Trade.sessionOf(ctx.b) == nil
			end, TradeLogic.COUNTDOWN + 20)).toBe(true)
			t.expect(ctx.TradeStore.writes()).toBe(writes + 1) -- one decision
			t.expect(owner(ctx, a1.id)[1]).toBe(ctx.b.Name)
			t.expect(#owner(ctx, a1.id)).toBe(1)
			t.expect(owner(ctx, b1.id)[1]).toBe(ctx.a.Name)
			local pb = ctx.PlayerData.get(ctx.b)
			t.expect(pb.pets[a1.id].sk).toBe(8)
			t.expect(pb.pets[a2.id].sk).toBe(2)
			t.expect(pb.pets[a1.id].src).toBe("trade")
			t.expect(ctx.PlayerData.get(ctx.a).pets[b1.id].sk).toBe(7)
			t.expect(#ctx.PlayerData.get(ctx.a).tradeHistory).toBe(math.min(20, historyA + 1))
			t.expect(pb.stats.trades).toBe(tradesB + 1)
			t.expect(pb.tradeHistory[1].got[1].sk).toBe(8)
			t.expect(ctx.Pets.isTradeLocked(ctx.a, a1.id)).toBe(false)
			t.expect(ctx.PlayerData.get(ctx.a).pendingTrade).toBe("")
		end
	)

	case("TRD-01-AC2 engine: forged offers are refused and the offer stays as it was", function(ctx: Ctx)
		local mine = grant(ctx, ctx.a, 5)
		local locked = grant(ctx, ctx.a, 5, { lk = true })
		local bound = grant(ctx, ctx.a, 5, { bd = true })
		local foreign = grant(ctx, ctx.b, 5)
		open(ctx)
		ctx.Guard.dispatch("TradeSetOffer", ctx.a, { mine.id })
		local s = ctx.Trade.sessionOf(ctx.a)
		local seven = {}
		for i = 1, 7 do
			seven[i] = grant(ctx, ctx.a, 5).id
		end
		local cases: { { list: any, why: string } } = {
			{ list = { locked.id }, why = "locked" },
			{ list = { bound.id }, why = "trade bound" },
			{ list = { foreign.id }, why = "not owned" },
			{ list = { mine.id, mine.id }, why = "duplicate" },
			{ list = seven, why = "offer full" },
			{ list = { 12 }, why = "args" },
		}
		for _, c in cases do
			ctx.RateLimit.clear(ctx.a)
			ctx.Guard.dispatch("TradeSetOffer", ctx.a, c.list)
			t.expect(lastReject(ctx, ctx.a)).toBe(`TradeSetOffer {c.why}`)
			t.expect(#s.sides[1].offer).toBe(1)
			t.expect(s.sides[1].offer[1]).toBe(mine.id)
		end
		t.expect(ctx.Pets.isTradeLocked(ctx.b, foreign.id)).toBe(false)
		ctx.Guard.dispatch("TradeCancel", ctx.a)
		t.expect(ctx.Pets.isTradeLocked(ctx.a, mine.id)).toBe(false)
	end)

	case("TRD-01-AC3 engine: prompt use, requests Off, a cancelled invite, 30 studs, walking away", function(ctx: Ctx)
		local Trade, Guard = ctx.Trade, ctx.Guard
		local function reset()
			for _, p in { ctx.a, ctx.b } do
				Trade.clearForTests(p)
				ctx.RateLimit.clear(p)
			end
		end
		-- (a) within 10 studs, B accepts: both have the window
		open(ctx)
		t.expect(ctx.a:GetAttribute("Trading")).toBe(true)
		t.expect(ctx.b:GetAttribute("Trading")).toBe(true)
		Guard.dispatch("TradeCancel", ctx.b)
		-- (b) B has Trade requests Off: no prompt (TradeOpen false), A's forged invite from 8 studs refused
		reset()
		Guard.dispatch("SettingSet", ctx.b, "tradeRequests", false)
		t.expect(waitFor(function()
			return ctx.b:GetAttribute("TradeOpen") == false
		end, 2)).toBe(true)
		place(ctx, 8)
		Guard.dispatch("TradeInvite", ctx.a, ctx.b.UserId)
		t.expect(lastReject(ctx, ctx.a)).toBe("TradeInvite trade off")
		-- (c) A's invite to B is pending, B turns Off: the invite is cancelled, A's forged accept refused
		reset()
		Guard.dispatch("SettingSet", ctx.b, "tradeRequests", true)
		task.wait(0.1)
		Guard.dispatch("TradeInvite", ctx.a, ctx.b.UserId)
		local inv = Trade.invitesOf(ctx.a)[1]
		t.expect(inv ~= nil).toBe(true)
		Guard.dispatch("SettingSet", ctx.b, "tradeRequests", false)
		t.expect(waitFor(function()
			return #Trade.invitesOf(ctx.a) == 0
		end, 2)).toBe(true)
		Guard.dispatch("TradeRespond", ctx.a, inv.id, true)
		t.expect(lastReject(ctx, ctx.a)).toBe("TradeRespond invite gone")
		Guard.dispatch("SettingSet", ctx.b, "tradeRequests", true)
		task.wait(0.1)
		-- (d) 30 studs
		reset()
		place(ctx, 30)
		Guard.dispatch("TradeInvite", ctx.a, ctx.b.UserId)
		t.expect(lastReject(ctx, ctx.a)).toBe("TradeInvite trade far")
		-- (e) invited at 8 studs, B walks to 30, then accepts: the distance is checked again
		reset()
		place(ctx, 8)
		Guard.dispatch("TradeInvite", ctx.a, ctx.b.UserId)
		local inv2 = Trade.invitesOf(ctx.b)[1]
		t.expect(inv2 ~= nil).toBe(true)
		place(ctx, 30)
		Guard.dispatch("TradeRespond", ctx.b, inv2.id, true)
		t.expect(lastReject(ctx, ctx.b)).toBe("TradeRespond trade far")
		t.expect(Trade.sessionOf(ctx.b)).toBe(nil)
		-- restricted account (IsPaidItemTradingAllowed false): refused by its own reason
		reset()
		place(ctx, 6)
		ctx.Perks.setPolicyForQA(ctx.b, false, false)
		t.expect(waitFor(function()
			return ctx.b:GetAttribute("TradeOpen") == false
		end, 2)).toBe(true)
		Guard.dispatch("TradeInvite", ctx.a, ctx.b.UserId)
		t.expect(lastReject(ctx, ctx.a)).toBe("TradeInvite trade policy")
		ctx.Perks.setPolicyForQA(ctx.b, false, true)
	end)

	case(
		"TRD-02-AC2 engine: B leaves during the countdown: cancelled, pets unlocked, exhibits unchanged",
		function(ctx: Ctx)
			local a1 = grant(ctx, ctx.a, 5)
			local b1 = grant(ctx, ctx.b, 5)
			local exA = table.clone(ctx.PlayerData.get(ctx.a).exhibit)
			local exB = table.clone(ctx.PlayerData.get(ctx.b).exhibit)
			local writes = ctx.TradeStore.writes()
			open(ctx)
			ctx.Guard.dispatch("TradeSetOffer", ctx.a, { a1.id })
			ctx.Guard.dispatch("TradeSetOffer", ctx.b, { b1.id })
			readyAndConfirm(ctx)
			t.expect(ctx.Trade.sessionOf(ctx.a).state).toBe("countdown")
			ctx.Trade.onLeave(ctx.b) -- what PlayerRemoving runs
			t.expect(ctx.Trade.sessionOf(ctx.a)).toBe(nil)
			task.wait(TradeLogic.COUNTDOWN + 1)
			t.expect(ctx.TradeStore.writes()).toBe(writes) -- nothing was decided
			t.expect(ctx.Pets.isTradeLocked(ctx.a, a1.id)).toBe(false)
			t.expect(ctx.Pets.isTradeLocked(ctx.b, b1.id)).toBe(false)
			t.expect(owner(ctx, a1.id)[1]).toBe(ctx.a.Name)
			t.expect(owner(ctx, b1.id)[1]).toBe(ctx.b.Name)
			for k, v in exA do
				t.expect(ctx.PlayerData.get(ctx.a).exhibit[k]).toBe(v)
			end
			for k, v in exB do
				t.expect(ctx.PlayerData.get(ctx.b).exhibit[k]).toBe(v)
			end
		end
	)

	case(
		"crash after the decision, then both reload: one owner per pet, grades kept (QLT-03-AC1 run 2)",
		function(ctx: Ctx)
			local a1 = grant(ctx, ctx.a, 8)
			local b1 = grant(ctx, ctx.b, 2)
			open(ctx)
			ctx.Guard.dispatch("TradeSetOffer", ctx.a, { a1.id })
			ctx.Guard.dispatch("TradeSetOffer", ctx.b, { b1.id })
			ctx.Trade.env.crashAt = "decided"
			readyAndConfirm(ctx)
			t.expect(waitFor(function()
				return ctx.Trade.sessionOf(ctx.a) == nil
			end, TradeLogic.COUNTDOWN + 20)).toBe(true)
			local id = ctx.PlayerData.get(ctx.a).pendingTrade
			t.expect(id ~= "").toBe(true) -- the crash left pendingTrade set, nothing applied
			t.expect(owner(ctx, a1.id)[1]).toBe(ctx.a.Name)
			local ledger = ctx.TradeStore.read(id)
			t.expect(ledger.state).toBe("committed")
			t.expect(ledger.a.give[1].sk).toBe(8) -- the ledger carries the grade (QLT-03-AC1)
			t.expect(ledger.b.give[1].sk).toBe(2)
			-- the next load settles it from the ledger (PlayerData ready step)
			ctx.PlayerData.reloadForQA(ctx.a)
			ctx.PlayerData.reloadForQA(ctx.b)
			t.expect(owner(ctx, a1.id)[1]).toBe(ctx.b.Name)
			t.expect(#owner(ctx, a1.id)).toBe(1)
			t.expect(owner(ctx, b1.id)[1]).toBe(ctx.a.Name)
			t.expect(#owner(ctx, b1.id)).toBe(1)
			t.expect(ctx.PlayerData.get(ctx.b).pets[a1.id].sk).toBe(8)
			t.expect(ctx.PlayerData.get(ctx.a).pets[b1.id].sk).toBe(2)
			t.expect(ctx.PlayerData.get(ctx.a).pendingTrade).toBe("")
			t.expect(ctx.PlayerData.get(ctx.b).tradeHistory[1].got[1].sk).toBe(8)
			ctx.Trade.clearForTests(ctx.a)
			ctx.Trade.clearForTests(ctx.b)
		end
	)

	case("a pendingTrade save that throws aborts: nothing moves, the pets unlock", function(ctx: Ctx)
		local a1 = grant(ctx, ctx.a, 5)
		local b1 = grant(ctx, ctx.b, 5)
		local writes = ctx.TradeStore.writes()
		open(ctx)
		ctx.Guard.dispatch("TradeSetOffer", ctx.a, { a1.id })
		ctx.Guard.dispatch("TradeSetOffer", ctx.b, { b1.id })
		ctx.Trade.env.failSave[ctx.b.UserId] = true
		readyAndConfirm(ctx)
		t.expect(waitFor(function()
			return ctx.Trade.sessionOf(ctx.a) == nil
		end, TradeLogic.COUNTDOWN + 25)).toBe(true)
		t.expect(ctx.TradeStore.writes()).toBe(writes)
		t.expect(owner(ctx, a1.id)[1]).toBe(ctx.a.Name)
		t.expect(owner(ctx, b1.id)[1]).toBe(ctx.b.Name)
		t.expect(ctx.PlayerData.get(ctx.a).pendingTrade).toBe("")
		t.expect(ctx.PlayerData.get(ctx.b).pendingTrade).toBe("")
		t.expect(ctx.Pets.isTradeLocked(ctx.a, a1.id)).toBe(false)
	end)

	case("a ledger outage: undecided, pets stay locked; the next load settles it as aborted", function(ctx: Ctx)
		local a1 = grant(ctx, ctx.a, 5)
		local b1 = grant(ctx, ctx.b, 5)
		open(ctx)
		ctx.Guard.dispatch("TradeSetOffer", ctx.a, { a1.id })
		ctx.Guard.dispatch("TradeSetOffer", ctx.b, { b1.id })
		ctx.TradeStore.failNextForQA(#ctx.TradeStore.RETRY_DELAYS + 1)
		readyAndConfirm(ctx)
		t.expect(waitFor(function()
			return ctx.Trade.isResolving(ctx.a) ~= nil
		end, TradeLogic.COUNTDOWN + 30)).toBe(true)
		t.expect(ctx.Pets.isTradeLocked(ctx.a, a1.id)).toBe(true) -- kept until the ledger answers
		t.expect(ctx.Trade.isBusy(ctx.a)).toBe(true)
		ctx.PlayerData.reloadForQA(ctx.a)
		ctx.PlayerData.reloadForQA(ctx.b)
		t.expect(owner(ctx, a1.id)[1]).toBe(ctx.a.Name)
		t.expect(owner(ctx, b1.id)[1]).toBe(ctx.b.Name)
		t.expect(ctx.PlayerData.get(ctx.a).pendingTrade).toBe("")
		ctx.Trade.clearForTests(ctx.a)
		ctx.Trade.clearForTests(ctx.b)
	end)

	case("a pet moved during the countdown, a double confirm and forged ids: one decision at most", function(ctx: Ctx)
		local a1 = grant(ctx, ctx.a, 5)
		local b1 = grant(ctx, ctx.b, 5)
		local writes = ctx.TradeStore.writes()
		open(ctx)
		ctx.Guard.dispatch("TradeSetOffer", ctx.a, { a1.id })
		ctx.Guard.dispatch("TradeSetOffer", ctx.b, { b1.id })
		readyAndConfirm(ctx)
		ctx.Guard.dispatch("TradeConfirm", ctx.b, seen(ctx)) -- double confirm
		ctx.Guard.dispatch("TradeRespond", ctx.b, "forged-invite", true) -- forged ids are refused
		t.expect(lastReject(ctx, ctx.b)).toBe("TradeRespond invite gone")
		-- the offered pet leaves A's profile behind the trade's back (a support fix, a bug)
		ctx.PlayerData.get(ctx.a).pets[a1.id] = nil
		t.expect(waitFor(function()
			return ctx.Trade.sessionOf(ctx.a) == nil
		end, TradeLogic.COUNTDOWN + 20)).toBe(true)
		t.expect(ctx.TradeStore.writes()).toBe(writes) -- aborted before the decision ("changed")
		t.expect(owner(ctx, b1.id)[1]).toBe(ctx.b.Name)
		t.expect(count(owner(ctx, a1.id))).toBe(0)
	end)

	-- Security audit 2026-12-04 (docs/reviews/2026-12-04-trade-security-audit.md) -------------------

	case("audit M1 engine: Ready and Confirm for the offer before a swap are refused 'changed'", function(ctx: Ctx)
		local a1, a9 = grant(ctx, ctx.a, 8), grant(ctx, ctx.a, 1)
		local b1 = grant(ctx, ctx.b, 5)
		open(ctx)
		ctx.Guard.dispatch("TradeSetOffer", ctx.a, { a1.id })
		ctx.Guard.dispatch("TradeSetOffer", ctx.b, { b1.id })
		local old = seen(ctx)
		ctx.Guard.dispatch("TradeReady", ctx.b, true, old)
		ctx.Guard.dispatch("TradeSetOffer", ctx.a, { a9.id }) -- the last-moment swap
		ctx.Guard.dispatch("TradeReady", ctx.a, true, seen(ctx))
		ctx.RateLimit.clear(ctx.b)
		ctx.Guard.dispatch("TradeReady", ctx.b, true, old) -- B's tap was for the old offer
		t.expect(lastReject(ctx, ctx.b)).toBe("TradeReady changed")
		local s = ctx.Trade.sessionOf(ctx.a)
		t.expect(s.sides[2].ready).toBe(false)
		ctx.Guard.dispatch("TradeReady", ctx.b, true, seen(ctx))
		ctx.Guard.dispatch("TradeConfirm", ctx.b, old)
		t.expect(lastReject(ctx, ctx.b)).toBe("TradeConfirm changed")
		t.expect(s.sides[2].confirmed).toBe(false)
		local view = ctx.Trade.view(ctx.b)
		t.expect(view.offer).toBe(s.offer) -- the window gets the version it sends back
		t.expect(view.them.user).toBe(ctx.a.Name) -- and the partner's @username (L5)
	end)

	case("audit M2 engine: a second commit within 20 s is refused; a low budget aborts busy", function(ctx: Ctx)
		local a1 = grant(ctx, ctx.a, 5)
		local b1 = grant(ctx, ctx.b, 5)
		local writes = ctx.TradeStore.writes()
		-- a low DataStore budget: aborted before pendingTrade, nothing written, pets unlocked
		open(ctx)
		ctx.Guard.dispatch("TradeSetOffer", ctx.a, { a1.id })
		ctx.Trade.env.budget = 0
		readyAndConfirm(ctx)
		t.expect(waitFor(function()
			return ctx.Trade.sessionOf(ctx.a) == nil
		end, TradeLogic.COUNTDOWN + 10)).toBe(true)
		t.expect(ctx.TradeStore.writes()).toBe(writes)
		t.expect(owner(ctx, a1.id)[1]).toBe(ctx.a.Name)
		t.expect(ctx.PlayerData.get(ctx.a).pendingTrade).toBe("")
		t.expect(ctx.Pets.isTradeLocked(ctx.a, a1.id)).toBe(false)
		ctx.Trade.env.budget = nil
		-- that commit counted: a new trade right away is refused at Confirm for both players
		for _, p in { ctx.a, ctx.b } do
			ctx.RateLimit.clear(p)
		end
		place(ctx, 6)
		ctx.Guard.dispatch("TradeInvite", ctx.b, ctx.a.UserId)
		local inv = ctx.Trade.invitesOf(ctx.a)[1]
		t.expect(inv ~= nil).toBe(true)
		ctx.Guard.dispatch("TradeRespond", ctx.a, inv.id, true)
		ctx.Guard.dispatch("TradeSetOffer", ctx.b, { b1.id })
		ctx.Guard.dispatch("TradeReady", ctx.a, true, seen(ctx))
		ctx.Guard.dispatch("TradeReady", ctx.b, true, seen(ctx))
		ctx.Guard.dispatch("TradeConfirm", ctx.a, seen(ctx))
		t.expect(lastReject(ctx, ctx.a)).toBe("TradeConfirm trade cooldown")
		ctx.Guard.dispatch("TradeConfirm", ctx.b, seen(ctx))
		t.expect(lastReject(ctx, ctx.b)).toBe("TradeConfirm trade cooldown")
		t.expect(ctx.Trade.sessionOf(ctx.a).state).toBe("open")
	end)

	case(
		"audit M3 engine: gives of a set pendingTrade stay locked even after the open-trade lock is cleared",
		function(ctx: Ctx)
			local a1 = grant(ctx, ctx.a, 5)
			local b1 = grant(ctx, ctx.b, 5)
			open(ctx)
			ctx.Guard.dispatch("TradeSetOffer", ctx.a, { a1.id })
			ctx.Guard.dispatch("TradeSetOffer", ctx.b, { b1.id })
			ctx.Trade.env.crashAt = "pendingSaved" -- the commit stops with pendingTrade saved, undecided
			readyAndConfirm(ctx)
			t.expect(waitFor(function()
				return ctx.Trade.isResolving(ctx.a) ~= nil
			end, TradeLogic.COUNTDOWN + 20)).toBe(true)
			local id = ctx.PlayerData.get(ctx.a).pendingTrade
			t.expect(id ~= "").toBe(true)
			ctx.Pets.setTradeLocked(ctx.a, nil) -- what QA `tradeLock(userId, nil)` does
			t.expect(ctx.Pets.isTradeLocked(ctx.a, a1.id)).toBe(true)
			ctx.Pets.remove(ctx.a, a1.id) -- a remover outside the trade is refused
			t.expect(owner(ctx, a1.id)[1]).toBe(ctx.a.Name)
			ctx.RateLimit.clear(ctx.a)
			ctx.Guard.dispatch("PetAction", ctx.a, "release", { a1.id })
			t.expect(owner(ctx, a1.id)[1]).toBe(ctx.a.Name)
			-- the next load settles it (nothing was decided: aborted) and the lock goes with pendingTrade
			ctx.PlayerData.reloadForQA(ctx.a)
			ctx.PlayerData.reloadForQA(ctx.b)
			t.expect(ctx.PlayerData.get(ctx.a).pendingTrade).toBe("")
			t.expect(ctx.Pets.isTradeLocked(ctx.a, a1.id)).toBe(false)
			t.expect(owner(ctx, a1.id)[1]).toBe(ctx.a.Name)
			t.expect(owner(ctx, b1.id)[1]).toBe(ctx.b.Name)
			t.expect(ctx.TradeStore.read(id).state).toBe("aborted")
		end
	)

	case("audit L5 engine: an invite to a player who is thawing is refused 'trade focus'", function(ctx: Ctx)
		local Ice = require(Systems:WaitForChild("Ice")) :: any
		local block = nil
		for _, b in Ice.all() do
			if b.reservedBy == nil and not b.cracked then
				block = b
				break
			end
		end
		if not block then
			t.skip("needs an unreserved ice block in the world")
		end
		place(ctx, 6)
		block.reservedBy = ctx.b -- B holds a thaw reservation (Thaw focus)
		local ok, err = pcall(function()
			ctx.Guard.dispatch("TradeInvite", ctx.a, ctx.b.UserId)
		end)
		block.reservedBy = nil
		if not ok then
			error(err, 0)
		end
		t.expect(lastReject(ctx, ctx.a)).toBe("TradeInvite trade focus")
		ctx.RateLimit.clear(ctx.a)
		ctx.Trade.clearForTests(ctx.a)
		ctx.Guard.dispatch("TradeInvite", ctx.a, ctx.b.UserId)
		t.expect(#ctx.Trade.invitesOf(ctx.b)).toBe(1)
	end)

	-- Codex audit 2026-12-04 #5: an invite sent while both were free, then either side starts a trace
	-- before B taps Accept: the accept is refused, the invite closes and no trade window opens.
	case("audit #5 engine: accept re-checks thaw focus on both sides", function(ctx: Ctx)
		local Ice = require(Systems:WaitForChild("Ice")) :: any
		local block = nil
		for _, b in Ice.all() do
			if b.reservedBy == nil and not b.cracked then
				block = b
				break
			end
		end
		if not block then
			t.skip("needs an unreserved ice block in the world")
		end
		for _, who in { { holder = ctx.b, why = "you focus" }, { holder = ctx.a, why = "trade focus" } } do
			for _, p in { ctx.a, ctx.b } do
				ctx.Trade.clearForTests(p)
				ctx.RateLimit.clear(p)
			end
			place(ctx, 6)
			ctx.Guard.dispatch("TradeInvite", ctx.a, ctx.b.UserId)
			local inv = ctx.Trade.invitesOf(ctx.b)[1]
			t.expect(inv ~= nil).toBe(true)
			block.reservedBy = who.holder -- the trace begins after the invite arrived
			local ok, err = pcall(function()
				ctx.Guard.dispatch("TradeRespond", ctx.b, inv.id, true)
			end)
			block.reservedBy = nil
			if not ok then
				error(err, 0)
			end
			t.expect(lastReject(ctx, ctx.b)).toBe(`TradeRespond {who.why}`)
			t.expect(ctx.Trade.sessionOf(ctx.a)).toBe(nil)
			t.expect(ctx.Trade.sessionOf(ctx.b)).toBe(nil)
			t.expect(#ctx.Trade.invitesOf(ctx.b)).toBe(0)
		end
	end)
	-- Exercise actual Guard offers and both settlement callbacks, including a recipient with zero outgoing units.
	for _, mode in { "swap", "gift", "recovery", "mixed", "earned" } do
		case(
			if mode == "earned"
				then "INV-01 earned boosts are bound and respect the cap"
				else `VOU-03 {mode} journals each paid side once`,
			function(ctx: Ctx)
				local analytics = require(Server:WaitForChild("Analytics")) :: any
				local logic = require(ReplicatedStorage.Shared.Logic.VoucherLogic) :: any
				local a, b = ctx.a, ctx.b
				local da, db = ctx.PlayerData.get(a), ctx.PlayerData.get(b)
				local levels = ctx.Trade.env.priceLevels
				local la, lb = levels[a.UserId], levels[b.UserId]
				local columns = {
					"vouchers",
					"earnedItems",
					"voucherStats",
					"earnedStats",
					"voucherHolds",
					"boosts",
					"purchases",
					"pendingGrants",
				}
				local items = require(Systems.Vouchers) :: any
				local used: { string } = {}
				local mixed = mode == "mixed"
				local units = if mixed then 3 else 2
				local saved: { [Player]: { [string]: any } } = {}
				local events: { [Player]: { string } } = { [a] = {}, [b] = {} }
				local keys = Enum.AnalyticsCustomFieldKeys
				local ok, err = pcall(function()
					for _, player in { a, b } do
						local profile = ctx.PlayerData.get(player)
						saved[player] = {}
						for _, column in columns do
							saved[player][column] = profile[column]
							profile[column] = {}
						end
						profile.boosts = { heatUntil = 0, incomeUntil = 0 }
						logic.sanitize(profile, os.time())
					end
					analytics.setBackend({
						economy = function() end,
						onboarding = function() end,
						custom = function(player: Player, name: string, value: number, fields: any)
							if name == "EarnedItemUsed" then
								table.insert(used, `{player.UserId}/{value}/{fields[keys.CustomField01.Name]}`)
							end
							if name == "VoucherTraded" and events[player] then
								table.insert(
									events[player],
									`{value}/{fields[keys.CustomField01.Name]}/{fields[keys.CustomField02.Name]}/{fields[keys.CustomField03.Name]}`
								)
							end
						end,
					})
					open(ctx)
					levels[a.UserId], levels[b.UserId] = 100, 100
					local function refuseBound(offer: any)
						local before = seen(ctx)
						local rejects = #ctx.Trade.rejections(a)
						ctx.RateLimit.clear(a)
						ctx.Guard.dispatch("TradeSetOffer", a, {}, offer)
						t.expect(#ctx.Trade.rejections(a)).toBe(rejects + 1)
						t.expect(lastReject(ctx, a)).toBe("TradeSetOffer bound")
						t.expect(seen(ctx)).toBe(before)
					end
					if mode == "earned" then
						local expiry = os.time() + 13800
						da.boosts.incomeUntil = expiry
						-- Isolate the album to avoid paying unrelated milestones during the trade.
						local achievements = require(ReplicatedStorage.Shared.Logic.AchievementLogic) :: any
						local fixture = table.clone(da)
						fixture.zones = { birch = true, amber = true, coral = true }
						fixture.album = {}
						fixture.achievements = { done = {}, counts = {}, steps = {}, backfilled = true }
						fixture.bestiaryLevel = 4
						fixture.followSlots = 4
						fixture.exhibit = {}
						for i = 1, 12 do
							fixture.album[PetsConfig.byBiome.coral[i].id] = { d = true, v = { normal = true } }
						end
						for _, due in achievements.due(fixture) do
							local ach = due.ach
							if ach.id == "coral.found12" or ach.id == "gen.research" then
								achievements.applyReward(da, ach, ach.tiers[due.tier].reward, os.time())
							end
						end
						t.expect(da.earnedItems.incomeRush10).toBe(1)
						t.expect(da.earnedItems.incomeRush15).toBe(1)
						t.expect(da.boosts.incomeUntil).toBe(expiry)
						refuseBound({ incomeRush10 = 1 })
						refuseBound({ incomeRush15 = 1 })
						refuseBound({ incomeRush10 = 1, incomeRush15 = 1 })
						t.expect(next(ctx.Trade.sessionOf(a).sides[1].vouchers)).toBe(nil)
						local accepted, reason = items.use(a, "incomeRush15")
						t.expect(accepted).toBe(false)
						t.expect(reason).toBe("Boost full (4 h max)")
						t.expect(da.earnedItems.incomeRush15).toBe(1)
						t.expect(da.boosts.incomeUntil).toBe(expiry)
						t.expect(items.use(a, "incomeRush10")).toBe(true)
						t.expect(da.boosts.incomeUntil).toBe(expiry + 600)
						t.expect(da.earnedItems.incomeRush10).toBe(nil)
						t.expect(da.earnedItems.incomeRush15).toBe(1)
						t.expect(#used).toBe(1)
						t.expect(used[1]).toBe(`{a.UserId}/10/incomeRush10`)
						t.expect(next(db.earnedItems)).toBe(nil)
						t.expect(next(db.vouchers)).toBe(nil)
						t.expect(next(db.earnedStats.got)).toBe(nil)
						t.expect(next(db.earnedStats.used)).toBe(nil)
						t.expect(db.boosts.incomeUntil).toBe(0)
						return true
					end
					assert(logic.add(da, "heatRush", "paid", if mixed then 4 else units))
					assert(logic.add(da, "heatRush", "earned", 1))
					if not mixed then
						assert(logic.add(db, "incomeRush", "paid", 1))
					end
					ctx.Guard.dispatch("TradeSetOffer", a, {}, { heatRush = units })
					local pet = nil
					if mixed then
						assert(logic.add(da, "incomeRush10", "earned", 1))
						pet = grant(ctx, b, 5)
						ctx.Guard.dispatch("TradeSetOffer", b, { pet.id })
						t.expect(items.use(a, "heatRush")).toBe(true)
						t.expect(da.earnedItems.heatRush).toBe(nil)
						t.expect(da.vouchers.heatRush).toBe(4)
						t.expect(items.use(a, "heatRush")).toBe(true)
						t.expect(da.vouchers.heatRush).toBe(3)
						local accepted, reason = items.use(a, "heatRush")
						t.expect(accepted).toBe(false)
						t.expect(reason).toBe("in trade")
						refuseBound({ heatRush = 3, incomeRush10 = 1 })
						t.expect(ctx.Trade.sessionOf(a).sides[1].vouchers.heatRush).toBe(3)
					elseif mode == "swap" then
						ctx.Guard.dispatch("TradeSetOffer", b, {}, { incomeRush = 1 })
					elseif mode == "recovery" then
						ctx.Trade.env.crashAt = "decided"
					end
					readyAndConfirm(ctx)
					t.expect(ctx.Trade.sessionOf(a).state).toBe("countdown")
					if mixed then
						local purchases = require(Systems.Purchases) :: any
						local receipts = require(Systems.Receipts) :: any
						local env = table.clone(purchases.env)
						env.save = function(_: Player, confirm: any)
							return confirm(da)
						end
						local receipt = {
							PurchaseId = `qa-mixed-{os.clock()}`,
							PlayerId = a.UserId,
							ProductId = purchases.testProductIdForQA("heatRush"),
							CurrencySpent = require(ReplicatedStorage.Shared.Products).byKey.heatRush.price,
						}
						t.expect((receipts.process(receipt, env))).toBe("PurchaseGranted")
						t.expect(da.vouchers.heatRush).toBe(4)
					end
					t.expect(waitFor(function()
						return ctx.Trade.sessionOf(a) == nil and ctx.Trade.sessionOf(b) == nil
					end, TradeLogic.COUNTDOWN + 20)).toBe(true)
					if mode == "recovery" then
						local id = da.pendingTrade
						t.expect(id ~= "").toBe(true)
						t.expect(db.pendingTrade).toBe(id)
						t.expect(ctx.TradeStore.read(id).state).toBe("committed")
						t.expect(#events[a] + #events[b]).toBe(0)
						ctx.Trade.env.crashAt = nil
						ctx.PlayerData.reloadForQA(a)
						ctx.PlayerData.reloadForQA(b)
						da, db = ctx.PlayerData.get(a), ctx.PlayerData.get(b)
						t.expect(da.pendingTrade).toBe("")
						t.expect(db.pendingTrade).toBe("")
					end
					t.expect(da.tradeHistory[1].gaveVouchers.heatRush).toBe(units)
					t.expect(db.tradeHistory[1].gotVouchers.heatRush).toBe(units)
					t.expect(da.voucherStats.given.heatRush).toBe(units)
					t.expect(db.voucherStats.got.heatRush).toBe(units)
					t.expect(db.vouchers.heatRush).toBe(units)
					t.expect(next(db.earnedItems)).toBe(nil)
					if mixed then
						assert(pet, "expected the other side's pet")
						t.expect(da.vouchers.heatRush).toBe(1)
						t.expect(da.earnedItems.incomeRush10).toBe(1)
						t.expect(da.earnedStats.used.heatRush).toBe(1)
						t.expect(da.earnedStats.got.heatRush).toBe(1)
						t.expect(da.earnedStats.got.incomeRush10).toBe(1)
						t.expect(#owner(ctx, pet.id)).toBe(1)
						t.expect(owner(ctx, pet.id)[1]).toBe(a.Name)
						t.expect(events[a][1]).toBe("3/heatRush/0/swap")
						t.expect(events[b][1]).toBe("0/none/3/swap")
					else
						t.expect(da.vouchers.heatRush or 0).toBe(0)
						t.expect(da.earnedItems.heatRush).toBe(1)
						t.expect(db.vouchers.incomeRush or 0).toBe(if mode == "swap" then 0 else 1)
						t.expect(da.vouchers.incomeRush or 0).toBe(if mode == "swap" then 1 else 0)
						t.expect(events[a][1]).toBe(if mode == "swap" then "2/heatRush/1/swap" else "2/heatRush/0/gift")
						t.expect(events[b][1]).toBe(if mode == "swap" then "1/incomeRush/2/swap" else "0/none/2/gift")
					end
					t.expect(ctx.Trade.settle(a, da)).toBe(true)
					t.expect(ctx.Trade.settle(b, db)).toBe(true)
					t.expect(#events[a]).toBe(1)
					t.expect(#events[b]).toBe(1)
					return true
				end)
				analytics.setBackend(nil)
				levels[a.UserId], levels[b.UserId] = la, lb
				for player, old in saved do
					local profile = ctx.PlayerData.get(player)
					if profile then
						for _, column in columns do
							profile[column] = old[column]
						end
						ctx.Perks.itemChanged(player)
					end
				end
				if not ok then
					error(err, 0)
				end
			end
		)
	end

	case("VOU-03 the private picker refreshes on spend and policy changes without changing the deal", function(ctx: Ctx)
		local a, b = ctx.a, ctx.b
		local trade = ctx.Trade
		local data = ctx.PlayerData.get(a)
		local saved = {
			data.vouchers.heatRush,
			data.earnedItems.heatRush,
			data.voucherHolds,
			data.boosts.heatUntil,
			data.earnedStats.used.heatRush,
			data.voucherStats.used.heatRush,
		}
		local levels = trade.env.priceLevels
		local la, lb = levels[a.UserId], levels[b.UserId]
		local ok, err = pcall(function()
			data.vouchers.heatRush = 4
			data.earnedItems.heatRush = 1
			data.voucherHolds = {}
			data.boosts.heatUntil = 0
			open(ctx)
			levels[a.UserId], levels[b.UserId] = 100, 100
			ctx.Guard.dispatch("TradeSetOffer", a, {}, { heatRush = 3 })
			local before = seen(ctx)
			local function sent(p: Player)
				return assert(trade.lastSentForQA(p))
			end
			t.expect(sent(a).voucherAvailable.heatRush).toBe(1)
			t.expect(sent(b).incomingVoucherNotes.heatRush).toBe(nil)
			local items = require(Systems:WaitForChild("Vouchers")) :: any
			t.expect(items.use(a, "heatRush")).toBe(true)
			t.expect(data.earnedItems.heatRush).toBe(nil)
			t.expect(data.vouchers.heatRush).toBe(4)
			t.expect(sent(a).voucherAvailable.heatRush).toBe(1)
			t.expect(items.use(a, "heatRush")).toBe(true)
			ctx.Perks.setPolicyForQA(b, true, true)
			t.expect(waitFor(function()
				return sent(a).voucherAvailable.heatRush == nil
					and sent(b).incomingVoucherNotes.heatRush == "You can't use this"
			end, 2)).toBe(true)
			t.expect(sent(a).incomingVoucherNotes.heatRush).toBe(nil)
			local used, why = items.use(a, "heatRush")
			t.expect(used).toBe(false)
			t.expect(why).toBe("in trade")
			t.expect(data.vouchers.heatRush).toBe(3)
			t.expect(sent(a).vouchers.heatRush).toBe(3)
			t.expect(seen(ctx)).toBe(before)
		end)
		trade.clearForTests(a)
		ctx.Perks.setPolicyForQA(b, false, true)
		levels[a.UserId], levels[b.UserId] = la, lb
		data.vouchers.heatRush, data.earnedItems.heatRush, data.voucherHolds, data.boosts.heatUntil, data.earnedStats.used.heatRush, data.voucherStats.used.heatRush =
			table.unpack(saved, 1, 6)
		if not ok then
			error(err, 0)
		end
	end)
end
