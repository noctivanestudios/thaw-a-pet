--!strict
-- TRD-01 pure specs (Logic/TradeLogic): the session state machine, forged offers (AC2), the invite
-- and accept checks behind each AC3 case (their engine halves are in TradeEngine.spec)
-- and the load repair of the trade fields. Runs offline: lune run tools/sim/run_specs.luau Trade.spec

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TradeLogic = require(Shared.Logic.TradeLogic) :: any
local PetsConfig = require(Shared.Config.Pets) :: any
local UiText = require(Shared.Config.UiText) :: any

local SP = PetsConfig.list[1].id

local function rec(id: string, extra: { [string]: any }?): any
	local r =
		{ id = id, sp = SP, sz = 1, va = "normal", stars = 1, sk = 5, lk = false, bd = false, src = "thaw", at = 0 }
	for k, v in (extra or {}) :: { [string]: any } do
		r[k] = v
	end
	return r
end

local function profileWith(ids: { string }, extra: { [string]: { [string]: any } }?): any
	local pets = {}
	for _, id in ids do
		pets[id] = rec(id, extra and extra[id])
	end
	return { pets = pets, exhibit = {}, followers = {}, pendingTrade = "" }
end

-- The server path of TradeSetOffer (Systems/Trade.setOffer): parse, check against the profile, then
-- the session. Returns (ok, reason).
local function offer(s: any, profile: any, userId: number, ...: any): (boolean, string?)
	local list, why = TradeLogic.parseOffer(select("#", ...), (...))
	if not list then
		return false, why
	end
	local ok, reason = TradeLogic.checkOffer(profile, list)
	if not ok then
		return false, reason
	end
	local done, refusal = TradeLogic.setOffer(s, userId, list, 0)
	return done, refusal
end

local function inviteCtx(over: { [string]: any }?): any
	local c: { [string]: any } = {
		self = false,
		present = true,
		fromOpen = true,
		toOpen = true,
		fromAllowed = true,
		toAllowed = true,
		distance = 8,
		fromBusy = false,
		toBusy = false,
		sinceLast = nil,
		pending = 0,
		duplicate = false,
	}
	for k, v in (over or {}) :: { [string]: any } do
		c[k] = v
	end
	return c
end

local function acceptCtx(over: { [string]: any }?): any
	local c: { [string]: any } = {
		exists = true,
		mine = true,
		age = 2,
		fromPresent = true,
		fromOpen = true,
		toOpen = true,
		fromAllowed = true,
		toAllowed = true,
		distance = 8,
		fromBusy = false,
		toBusy = false,
	}
	for k, v in (over or {}) :: { [string]: any } do
		c[k] = v
	end
	return c
end

return function(t: any)
	t.test("R48: mixed offer validates type, cell limit and paid origin", function()
		local _, _, vouchers = TradeLogic.parseOffer(2, { "pet" }, { vip = 99 })
		t.expect(vouchers and vouchers.vip).toBe(99)
		local _, unknown = TradeLogic.parseOffer(2, {}, { fabricatedType = 1 })
		t.expect(unknown).toBe("unknown voucher")
		local _, bound = TradeLogic.parseOffer(2, {}, { incomeRush10 = 1 })
		t.expect(bound).toBe("bound")
		local _, extra = TradeLogic.parseOffer(3, {}, { vip = 1 })
		t.expect(extra).toBe("args")
		local _, origin = TradeLogic.parseOffer(2, {}, { vip = { origin = "earned", count = 1 } })
		t.expect(origin).toBe("args")
		local _, badCount = TradeLogic.parseOffer(2, {}, { vip = 0 / 0 })
		t.expect(badCount).toBe("voucher count")
		local _, full = TradeLogic.parseOffer(2, { "a", "b", "c", "d", "e", "f" }, { vip = 1 })
		t.expect(full).toBe("offer full")
	end)

	t.test("R48: voucher-only confirmation and a count-only change reset countdown and both confirmations", function()
		local s = TradeLogic.newSession("trade", 1, 2, 0)
		TradeLogic.setOffer(s, 1, {}, 0, { vip = 1 })
		TradeLogic.setReady(s, 1, true, 3, s.offer)
		TradeLogic.setReady(s, 2, true, 3, s.offer)
		t.expect((TradeLogic.confirm(s, 1, 3, s.offer))).toBe(true)
		local _, _, started = TradeLogic.confirm(s, 2, 3, s.offer)
		t.expect(started).toBe(true)
		t.expect(s.state).toBe("countdown")
		local seen = s.offer
		local _, _, changed = TradeLogic.setOffer(s, 1, {}, 4, { vip = 2 })
		t.expect(changed).toBe(true)
		t.expect(s.offer).toBe(seen + 1)
		t.expect(s.state).toBe("open")
		for _, side in s.sides do
			t.expect(side.ready).toBe(false)
			t.expect(side.confirmed).toBe(false)
		end
	end)

	t.test("R48: stack room, frozen and held paid units, and unknown price levels", function()
		local profile = {
			vouchers = { vip = 999 },
			earnedItems = { vip = 30 },
			voucherHolds = { { t = "vip", n = 995, u = 100 } },
			sec = { items = { ["paid:vip"] = { n = 1 } } },
		}
		t.expect(TradeLogic.checkVouchers(profile, { vip = 3 }, 99)).toBe(nil)
		t.expect(TradeLogic.checkVouchers(profile, { vip = 4 }, 99)).toBe("not enough vouchers")
		t.expect(TradeLogic.vouchersFit(profile, { vip = 2 }, { vip = 2 })).toBe(true)
		t.expect(TradeLogic.vouchersFit(profile, {}, { vip = 1 })).toBe(false)
		t.expect(TradeLogic.voucherPolicy(nil, nil)).toBe(false)
		t.expect(TradeLogic.voucherPolicy(1000, 999)).toBe(false)
		t.expect(TradeLogic.voucherPolicy(999, 999)).toBe(true)
	end)

	t.test("TRD-01-AC1 pure: a change clears both Ready; re-ready and double confirm start one countdown", function()
		local s = TradeLogic.newSession("T1", 1, 2, 0)
		t.expect((TradeLogic.setOffer(s, 1, { "a1", "a2" }, 0))).toBe(true)
		t.expect((TradeLogic.setOffer(s, 2, { "b1" }, 0))).toBe(true)
		TradeLogic.setReady(s, 1, true, 1, s.offer)
		TradeLogic.setReady(s, 2, true, 1, s.offer)
		t.expect(TradeLogic.bothReady(s)).toBe(true)
		-- A changes the offer: both Ready cleared
		local ok, _, changed = TradeLogic.setOffer(s, 1, { "a1" }, 2)
		t.expect(ok).toBe(true)
		t.expect(changed).toBe(true)
		t.expect(s.sides[1].ready).toBe(false)
		t.expect(s.sides[2].ready).toBe(false)
		-- Confirm needs both Ready
		local c0, why0 = TradeLogic.confirm(s, 1, 2, s.offer)
		t.expect(c0).toBe(false)
		t.expect(why0).toBe("not ready")
		TradeLogic.setReady(s, 1, true, 3, s.offer)
		TradeLogic.setReady(s, 2, true, 3, s.offer)
		local c1, _, started1 = TradeLogic.confirm(s, 1, 4, s.offer)
		t.expect(c1).toBe(true)
		t.expect(started1).toBe(false)
		-- double confirm by A: a no-op
		local c2, _, started2 = TradeLogic.confirm(s, 1, 4, s.offer)
		t.expect(c2).toBe(true)
		t.expect(started2).toBe(false)
		local c3, _, started3 = TradeLogic.confirm(s, 2, 4.5, s.offer)
		t.expect(c3).toBe(true)
		t.expect(started3).toBe(true)
		t.expect(s.state).toBe("countdown")
		-- a third Confirm during the countdown changes nothing
		local version = s.version
		local c4, _, started4 = TradeLogic.confirm(s, 2, 5, s.offer)
		t.expect(c4).toBe(true)
		t.expect(started4).toBe(false)
		t.expect(s.version).toBe(version)
		t.expect(TradeLogic.due(s, version, 4.5 + TradeLogic.COUNTDOWN - 0.01)).toBe(false)
		t.expect(TradeLogic.due(s, version, 4.5 + TradeLogic.COUNTDOWN)).toBe(true)
		t.expect(TradeLogic.beginCommit(s)).toBe(true)
		t.expect(TradeLogic.beginCommit(s)).toBe(false) -- the commit runs once
		local o, why = TradeLogic.setOffer(s, 1, { "a2" }, 9)
		t.expect(o).toBe(false)
		t.expect(why).toBe("trade closing")
	end)

	t.test("countdown: an offer change or Ready off stops it; the old timer is not due", function()
		local s = TradeLogic.newSession("T2", 1, 2, 0)
		TradeLogic.setOffer(s, 1, { "a1" }, 0)
		TradeLogic.setReady(s, 1, true, 0, s.offer)
		TradeLogic.setReady(s, 2, true, 0, s.offer)
		TradeLogic.confirm(s, 1, 0, s.offer)
		TradeLogic.confirm(s, 2, 0, s.offer)
		local v = s.version
		t.expect(s.state).toBe("countdown")
		-- a repeated Ready on is a no-op and does not stop it
		TradeLogic.setReady(s, 2, true, 1, s.offer)
		t.expect(s.state).toBe("countdown")
		t.expect(s.version).toBe(v)
		TradeLogic.setOffer(s, 2, { "b9" }, 1)
		t.expect(s.state).toBe("open")
		t.expect(s.sides[1].confirmed).toBe(false)
		t.expect(TradeLogic.due(s, v, 10)).toBe(false)
		-- again, then Ready off
		TradeLogic.setReady(s, 1, true, 2, s.offer)
		TradeLogic.setReady(s, 2, true, 2, s.offer)
		TradeLogic.confirm(s, 1, 2, s.offer)
		TradeLogic.confirm(s, 2, 2, s.offer)
		t.expect(s.state).toBe("countdown")
		TradeLogic.setReady(s, 1, false, 3, s.offer)
		t.expect(s.state).toBe("open")
		t.expect(s.sides[2].ready).toBe(false)
		t.expect(TradeLogic.beginCommit(s)).toBe(false)
	end)

	t.test("confirm refuses an empty trade; a gift (one side empty) is allowed", function()
		local s = TradeLogic.newSession("T3", 1, 2, 0)
		TradeLogic.setReady(s, 1, true, 0, s.offer)
		TradeLogic.setReady(s, 2, true, 0, s.offer)
		local ok, why = TradeLogic.confirm(s, 1, 0, s.offer)
		t.expect(ok).toBe(false)
		t.expect(why).toBe("empty")
		TradeLogic.setOffer(s, 2, { "b1" }, 1)
		TradeLogic.setReady(s, 1, true, 1, s.offer)
		TradeLogic.setReady(s, 2, true, 1, s.offer)
		t.expect((TradeLogic.confirm(s, 1, 1, s.offer))).toBe(true)
	end)

	t.test(
		"TRD-01-AC2 forged offers (locked, bound, foreign, duplicate, > 6, bad shapes) leave the offer unchanged",
		function()
			local ids = { "a1", "a2", "a3", "a4", "a5", "a6", "a7", "lk1", "bd1", "sh1" }
			-- sh1: a pet of a shelved species saved before spec rev 159 (Config/Pets.SHELVED)
			local A = profileWith(ids, { lk1 = { lk = true }, bd1 = { bd = true }, sh1 = { sp = "mimic_crate" } })
			local s = TradeLogic.newSession("T4", 1, 2, 0)
			t.expect((offer(s, A, 1, { "a1", "a2" }))).toBe(true)
			TradeLogic.setReady(s, 1, true, 0, s.offer)
			TradeLogic.setReady(s, 2, true, 0, s.offer)
			local version = s.version
			local cases: { any } = {
				{ args = { { "a1", "lk1" } }, n = 1, reason = "locked" },
				{ args = { { "bd1" } }, n = 1, reason = "trade bound" },
				{ args = { { "a1", "sh1" } }, n = 1, reason = "shelved" },
				{ args = { { "a1", "B-owned-uid" } }, n = 1, reason = "not owned" },
				{ args = { { "a1", "a1" } }, n = 1, reason = "duplicate" },
				{ args = { { "a1", "a2", "a3", "a4", "a5", "a6", "a7" } }, n = 1, reason = "offer full" },
				{ args = { "a1" :: any }, n = 1, reason = "args" },
				{ args = { { x = "a1" } }, n = 1, reason = "args" },
				{ args = { { "a1", 5 :: any } }, n = 1, reason = "args" },
				{ args = { { string.rep("x", 65) } }, n = 1, reason = "args" },
				{ args = { { "a1" } :: any, "extra" }, n = 2, reason = "args" },
				{ args = {}, n = 0, reason = "args" },
			}
			t.expect(UiText.reason.shelved ~= nil).toBe(true) -- rev 159: the refusal has its toast
			for _, c in cases do
				local ok, why = offer(s, A, 1, table.unpack(c.args, 1, c.n))
				t.expect(ok).toBe(false)
				t.expect(why).toBe(c.reason)
				t.expect(#s.sides[1].offer).toBe(2)
				t.expect(s.sides[1].offer[1]).toBe("a1")
				t.expect(s.sides[1].ready).toBe(true) -- a refused forgery clears nothing
				t.expect(s.version).toBe(version)
			end
			-- exactly 6 is fine; the same list again is a no-op that keeps Ready
			t.expect((offer(s, A, 1, { "a1", "a2", "a3", "a4", "a5", "a6" }))).toBe(true)
			t.expect(s.sides[1].ready).toBe(false)
			TradeLogic.setReady(s, 1, true, 1, s.offer)
			t.expect((offer(s, A, 1, { "a1", "a2", "a3", "a4", "a5", "a6" }))).toBe(true)
			t.expect(s.sides[1].ready).toBe(true)
			-- a player outside the session
			local ok3, why3 = TradeLogic.setOffer(s, 3, { "a1" }, 1)
			t.expect(ok3).toBe(false)
			t.expect(why3).toBe("no trade")
		end
	)

	t.test("TRD-01-AC3 unit: each invite and accept case is refused by its own reason", function()
		-- (a) within 10 studs, both On: invite and accept pass
		t.expect((TradeLogic.checkInvite(inviteCtx({ distance = 9.5 })))).toBe(true)
		t.expect((TradeLogic.checkAccept(acceptCtx({ distance = 9.5 })))).toBe(true)
		-- (b) B has Trade requests Off: A's forged invite from 8 studs
		local okB, whyB = TradeLogic.checkInvite(inviteCtx({ toOpen = false }))
		t.expect(okB).toBe(false)
		t.expect(whyB).toBe("trade off")
		-- (c) B turned Off: C's pending invite was cancelled; C forges TradeRespond-accept
		local okC, whyC = TradeLogic.checkAccept(acceptCtx({ exists = false, mine = false }))
		t.expect(okC).toBe(false)
		t.expect(whyC).toBe("invite gone")
		-- (c') the forgery on an invite that still existed: not C's to answer
		local okC2, whyC2 = TradeLogic.checkAccept(acceptCtx({ mine = false }))
		t.expect(okC2).toBe(false)
		t.expect(whyC2).toBe("invite not yours")
		-- (d) invite from 30 studs
		local okD, whyD = TradeLogic.checkInvite(inviteCtx({ distance = 30 }))
		t.expect(okD).toBe(false)
		t.expect(whyD).toBe("trade far")
		-- (e) invited at 8 studs, accepted at 30: the distance is checked again
		local okE, whyE = TradeLogic.checkAccept(acceptCtx({ distance = 30 }))
		t.expect(okE).toBe(false)
		t.expect(whyE).toBe("trade far")
		-- the server's slack: 12 studs passes, 12.01 does not; no character, NaN refused
		t.expect((TradeLogic.checkInvite(inviteCtx({ distance = 12 })))).toBe(true)
		t.expect((select(2, TradeLogic.checkInvite(inviteCtx({ distance = 12.01 }))))).toBe("trade far")
		local noCharacter = inviteCtx()
		noCharacter.distance = nil
		t.expect((select(2, TradeLogic.checkInvite(noCharacter)))).toBe("trade far")
		t.expect((select(2, TradeLogic.checkInvite(inviteCtx({ distance = 0 / 0 }))))).toBe("trade far")
	end)

	t.test("invite abuse: self, absent, own Off, policy, busy, duplicate, 3 pending, 5 s cooldown", function()
		local function why(over: { [string]: any }): string?
			return (select(2, TradeLogic.checkInvite(inviteCtx(over))))
		end
		t.expect(why({ self = true })).toBe("self")
		t.expect(why({ present = false })).toBe("absent")
		t.expect(why({ fromOpen = false })).toBe("your trade off")
		t.expect(why({ toAllowed = false })).toBe("trade policy")
		t.expect(why({ fromAllowed = false })).toBe("trade policy")
		t.expect(why({ fromBusy = true })).toBe("you trading")
		t.expect(why({ toBusy = true })).toBe("trading")
		t.expect(why({ duplicate = true })).toBe("invite pending")
		t.expect(why({ pending = 3 })).toBe("invite limit")
		t.expect(why({ pending = 2 })).toBe(nil)
		t.expect(why({ sinceLast = 4.9 })).toBe("invite cooldown")
		t.expect(why({ sinceLast = 5 })).toBe(nil)
	end)

	t.test("accept abuse: expired, inviter gone, Off on either side, policy, busy", function()
		local function why(over: { [string]: any }): string?
			return (select(2, TradeLogic.checkAccept(acceptCtx(over))))
		end
		t.expect(why({ age = TradeLogic.INVITE_TTL + 0.1 })).toBe("invite expired")
		t.expect(why({ fromPresent = false })).toBe("absent")
		t.expect(why({ toOpen = false })).toBe("trade off")
		t.expect(why({ fromOpen = false })).toBe("trade off")
		t.expect(why({ toAllowed = false })).toBe("trade policy")
		t.expect(why({ fromAllowed = false })).toBe("trade policy")
		t.expect(why({ fromBusy = true })).toBe("trading")
		t.expect(why({ toBusy = true })).toBe("you trading")
	end)

	-- Codex audit 2026-12-04 #5: a request could open over a live trace, and accept did not re-check thaw
	t.test("audit #5 thaw and chase focus: refused at invite and accept for either side; the card waits", function()
		local function inv(over: { [string]: any }): string?
			return (select(2, TradeLogic.checkInvite(inviteCtx(over))))
		end
		local function acc(over: { [string]: any }): string?
			return (select(2, TradeLogic.checkAccept(acceptCtx(over))))
		end
		t.expect(inv({ toFocus = true })).toBe("trade focus")
		t.expect(inv({ fromFocus = true })).toBe("you focus")
		t.expect(inv({ toFocus = false, fromFocus = false })).toBe(nil)
		-- accept: the inviter began thawing or chasing after sending, or the responder did
		t.expect(acc({ fromFocus = true })).toBe("trade focus")
		t.expect(acc({ toFocus = true })).toBe("you focus")
		t.expect(acc({ fromFocus = true, toFocus = true })).toBe("trade focus")
		t.expect(acc({ fromFocus = false, toFocus = false })).toBe(nil)
		-- a trade window still wins over focus (it is the stronger state to report)
		t.expect(acc({ toBusy = true, toFocus = true })).toBe("you trading")
		-- both codes have a player text
		t.expect(UiText.reason["trade focus"] ~= nil and UiText.reason["you focus"] ~= nil).toBe(true)
		-- the client's card: held while busy (the bar keeps running), shown when free, dropped once expired
		local ttl = TradeLogic.INVITE_TTL
		t.expect(TradeLogic.requestStep(0, ttl, true)).toBe("hold")
		t.expect(TradeLogic.requestStep(ttl - 0.1, ttl, true)).toBe("hold")
		t.expect(TradeLogic.requestStep(3, ttl, false)).toBe("show")
		t.expect(TradeLogic.requestStep(ttl, ttl, false)).toBe("drop")
		t.expect(TradeLogic.requestStep(ttl + 5, ttl, true)).toBe("drop")
		t.expect(TradeLogic.requestStep(0 / 0, ttl, false)).toBe("drop")
	end)

	-- Codex audit 2026-12-05 N2: the recipient accepts just as the inviter taps a block. The server runs
	-- the two start paths one after the other in either order: TradeRespond (checkAccept with both
	-- players' live focus: a reservation or a chase) and TraceBegin (checkThaw with the player's live
	-- trade window). Whichever comes first wins; the second is refused, so a trade window and a trace
	-- never coexist. Before the fix TraceBegin had no trade check and the accept-first order let both run.
	t.test("audit 2026-12-05 N2: trade accept and a trace begin exclude each other in both orders", function()
		type World = { session: boolean, reserved: { [string]: boolean } }
		local function accept(w: World): (boolean, string?)
			local ok, why = TradeLogic.checkAccept(acceptCtx({
				fromFocus = w.reserved.inviter == true,
				toFocus = w.reserved.recipient == true,
				fromBusy = w.session,
				toBusy = w.session,
			}))
			if ok then
				w.session = true
			end
			return ok, why
		end
		local function begin(w: World, who: string): (boolean, string?)
			local ok, why = TradeLogic.checkThaw(w.session)
			if ok then
				w.reserved[who] = true
			end
			return ok, why
		end
		for _, who in { "inviter", "recipient" } do
			-- thaw first: the accept is refused for focus, no window opens
			local w1: World = { session = false, reserved = {} }
			t.expect((begin(w1, who))).toBe(true)
			local ok1, why1 = accept(w1)
			t.expect(ok1).toBe(false)
			t.expect(why1).toBe(if who == "inviter" then "trade focus" else "you focus")
			t.expect(w1.session).toBe(false)
			-- accept first: the trace is refused while the window is open, no reservation is taken
			local w2: World = { session = false, reserved = {} }
			t.expect((accept(w2))).toBe(true)
			local ok2, why2 = begin(w2, who)
			t.expect(ok2).toBe(false)
			t.expect(why2).toBe("you trading")
			t.expect(w2.reserved[who]).toBe(nil)
			-- never both at once, in either order
			t.expect(w1.session and next(w1.reserved) ~= nil).toBe(false)
			t.expect(w2.session and next(w2.reserved) ~= nil).toBe(false)
		end
		-- no trade: the trace begins
		t.expect((TradeLogic.checkThaw(false))).toBe(true)
		t.expect(UiText.reason["you trading"] ~= nil).toBe(true)
	end)

	t.test("QLT-03: a card and a received pet keep the Spark grade; the nickname never travels", function()
		local r = rec("x1", { sk = 8, nk = "Secret name", lk = true, zn = "amber", stars = 3, va = "golden", sz = 1.4 })
		local card = TradeLogic.card(r)
		t.expect(card.sk).toBe(8)
		t.expect(card.nk).toBe(nil)
		local got = TradeLogic.received(card, 1234)
		t.expect(got.id).toBe("x1")
		t.expect(got.sk).toBe(8)
		t.expect(got.stars).toBe(3)
		t.expect(got.va).toBe("golden")
		t.expect(got.sz).toBe(1.4)
		t.expect(got.zn).toBe("amber")
		t.expect(got.nk).toBe(nil)
		t.expect(got.lk).toBe(false)
		t.expect(got.bd).toBe(false)
		t.expect(got.src).toBe("trade")
		t.expect(got.at).toBe(1234)
		t.expect(TradeLogic.historyPet(r).sk).toBe(8)
	end)

	t.test("load repair: history and pendingTrade", function()
		local hist = {}
		for i = 1, 25 do
			hist[i] = { id = `t{i}` }
		end
		local data: any = { wishlist = { SP, "nope", SP, 5 }, tradeHistory = hist, pendingTrade = 7 }
		local repaired = TradeLogic.repair(data)
		t.expect(#repaired).toBe(2)
		t.expect(#data.wishlist).toBe(4) -- leave archived fields alone
		t.expect(#data.tradeHistory).toBe(TradeLogic.HISTORY_MAX)
		t.expect(data.tradeHistory[1].id).toBe("t1")
		t.expect(data.pendingTrade).toBe("")
		local clean: any = { wishlist = { SP }, tradeHistory = {}, pendingTrade = "abc" }
		t.expect(#TradeLogic.repair(clean)).toBe(0)
		t.expect(clean.pendingTrade).toBe("abc") -- a real pending trade is kept for the ledger
	end)

	-- Security audit 2026-12-04 (docs/reviews/2026-12-04-trade-security-audit.md) -------------------

	t.test("audit M1: Ready and Confirm for an older offer version are refused 'changed'", function()
		local s = TradeLogic.newSession("T9", 1, 2, 0)
		TradeLogic.setOffer(s, 1, { "a1" }, 0)
		TradeLogic.setOffer(s, 2, { "b1" }, 0)
		local seen = s.offer
		t.expect((TradeLogic.setReady(s, 1, true, 1, seen))).toBe(true)
		t.expect((TradeLogic.setReady(s, 2, true, 1, seen))).toBe(true)
		-- the attacker swaps, then readies again for the new offer right away
		TradeLogic.setOffer(s, 1, { "a9" }, 2)
		t.expect(s.offer).toBe(seen + 1)
		t.expect((TradeLogic.setReady(s, 1, true, 2, s.offer))).toBe(true)
		-- the victim's Ready (in flight, or from a stale window) still carries the old version
		local ok, why = TradeLogic.setReady(s, 2, true, 2, seen)
		t.expect(ok).toBe(false)
		t.expect(why).toBe("changed")
		t.expect(s.sides[2].ready).toBe(false)
		-- Ready off is always accepted, whatever the version
		t.expect((TradeLogic.setReady(s, 1, false, 3, seen))).toBe(true)
		-- Confirm for an older version is refused, the current one counts
		TradeLogic.setReady(s, 1, true, 4, s.offer)
		TradeLogic.setReady(s, 2, true, 4, s.offer)
		local c, cwhy = TradeLogic.confirm(s, 2, 4, seen)
		t.expect(c).toBe(false)
		t.expect(cwhy).toBe("changed")
		t.expect(s.sides[2].confirmed).toBe(false)
		t.expect((TradeLogic.confirm(s, 2, 4, s.offer))).toBe(true)
		-- Ready changes do not bump the offer version (only offer changes do)
		local before = s.offer
		TradeLogic.setReady(s, 1, false, 5, before)
		TradeLogic.setReady(s, 1, true, 5, before)
		t.expect(s.offer).toBe(before)
	end)

	t.test("audit M2: commits are paced (20 s apart, 60 per hour)", function()
		t.expect(TradeLogic.paceBlock(nil, 100)).toBe(nil)
		local times = TradeLogic.notePace(nil, 100)
		t.expect(TradeLogic.paceBlock(times, 119)).toBe("trade cooldown")
		t.expect(TradeLogic.paceBlock(times, 120)).toBe(nil)
		local list: { number } = {}
		for i = 0, 59 do
			list = TradeLogic.notePace(list, 1000 + i * 20)
		end
		local last = 1000 + 59 * 20
		t.expect(TradeLogic.paceBlock(list, last + 20)).toBe("trade limit")
		-- an hour after the first one, a slot frees up and old entries drop out
		t.expect(TradeLogic.paceBlock(list, 1000 + 3600)).toBe(nil)
		t.expect(#TradeLogic.notePace(list, 1000 + 3600 + 5)).toBe(60) -- the first entry left, 59 + the new one
	end)
end
