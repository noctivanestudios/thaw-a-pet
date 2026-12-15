--!strict
-- SAFE-05 engine specs (AC2, AC3 in the server; Codex test review S5-H2, S5-H3, S5-H4): two real players in one
-- Studio test server (Test > Clients and Servers, 2 players), the real Guard pipelines (Guard.dispatch sends a
-- call exactly as a client's would arrive; Guard.muted catches the toast each refusal sends the client). Run
-- inside the live server: ServerStorage.QA:Invoke("runTests", -1, "KillSwitchEngine", -2) (t.skip without two
-- loaded players). Profiles are marked QA (every change rolls back when the session ends) and each case puts
-- back the pets, trade history and flags it changed.
--   * AC2 mechanics: each switch on refuses its own path with one `paused` refusal and one toast, with the
--     player's state exactly unchanged; off (every other switch on) the same call does its work.
--   * AC2 trade: on a live window and a pending invite every step refuses (accept too) while decline and
--     Cancel work; the switch closes open windows with nothing moved; a pause at the commit's last check
--     (before anything is locked) closes it with no lock and no ledger write; a pause after the durable
--     decision settles exactly once.
--   * AC2 income: each of the seven sources withheld with its exact amount in the journal's `wh`, the six
--     others paying exactly; one notice per pause; with `shop` and every source on, prompts stop and a Coin
--     Pack receipt through Purchases.processReceipt (the MarketplaceService.ProcessReceipt callback) pays once,
--     also when the same receipt is delivered again.
--   * AC3: the live read loop (its own 1 s scheduler, no hand stepping) with ports that fail, answer, then
--     fail again: trade held with "Trading is starting up." while income and pet grants run; the mirror poll
--     alone ends the hold and brings a switch within 10 s; renewed failures keep the state.
-- The pure rules, propagation timing and malformed-state policy are tests/KillSwitch.spec (offline).

local QaTarget = require(script.Parent.QaTarget) :: any
local QaRewards = require(script.Parent.QaRewards)
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Server = ServerScriptService:WaitForChild("Server")
local Systems = Server:WaitForChild("Systems")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local PetsConfig = require(Shared:WaitForChild("Config"):WaitForChild("Pets")) :: any
local UiText = require(Shared.Config:WaitForChild("UiText")) :: any
local Products = require(Shared:WaitForChild("Products")) :: any
local PetLogic = require(Shared:WaitForChild("Logic"):WaitForChild("PetLogic")) :: any
local TradeLogic = require(Shared.Logic:WaitForChild("TradeLogic")) :: any

local MECHANIC_CASES = { "release", "evolve", "rename", "shop", "vipDaily", "trade" }
local SOURCES = { "Catch", "Income", "CoreIce", "GreatIce", "Comet", "Milestone", "VipDaily" }

type Ctx = {
	a: Player,
	b: Player,
	PlayerData: any,
	KillSwitch: any,
	Guard: any,
	RateLimit: any,
	Trade: any,
	TradeStore: any,
	Pets: any,
	PetNames: any,
	Perks: any,
	Movement: any,
	Wallet: any,
	Journal: any,
	Purchases: any,
	VipDaily: any,
	rejects: { { player: Player, remote: string, reason: string } },
	notes: { any },
	prompts: number,
	rev: number,
}

type Snap = {
	pets: { [string]: boolean },
	restoreRewards: () -> (),
	extra: { [string]: any },
	tradeRequests: boolean,
	policy: any,
	vip: boolean?,
}

return function(t: any)
	local function setup(): Ctx
		local list = QaTarget.participants()
		if not RunService:IsStudio() or not RunService:IsRunning() or #list < 2 then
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
			KillSwitch = require(Systems:WaitForChild("KillSwitch")) :: any,
			Guard = require(Server:WaitForChild("Net"):WaitForChild("Guard")) :: any,
			RateLimit = require(Server.Net:WaitForChild("RateLimit")) :: any,
			Trade = require(Systems:WaitForChild("Trade")) :: any,
			TradeStore = require(Server.Data:WaitForChild("TradeStore")) :: any,
			Pets = require(Systems:WaitForChild("Pets")) :: any,
			PetNames = require(Systems:WaitForChild("PetNames")) :: any,
			Perks = require(Systems:WaitForChild("Perks")) :: any,
			Movement = require(Systems:WaitForChild("Movement")) :: any,
			Wallet = require(Systems:WaitForChild("Wallet")) :: any,
			Journal = require(Systems:WaitForChild("Journal")) :: any,
			Purchases = require(Systems:WaitForChild("Purchases")) :: any,
			VipDaily = require(Systems:WaitForChild("VipDaily")) :: any,
			rejects = {},
			notes = {},
			prompts = 0,
			rev = 0,
		}
		if ctx.Trade.isBusy(a) or ctx.Trade.isBusy(b) then
			t.skip("finish both participants' trades before running the switch tests")
		end
		return ctx
	end

	local function snapshot(ctx: Ctx): { [Player]: Snap }
		local out: { [Player]: Snap } = {}
		for _, p in { ctx.a, ctx.b } do
			local profile = ctx.PlayerData.get(p)
			local pets: { [string]: boolean } = {}
			for id in profile.pets do
				pets[id] = true
			end
			-- QaRewards covers discoveries, wallet, earned counters and deferred rewards.
			-- The mocked receipt also changes the purchase ledger and paid inventory.
			local extra: { [string]: any } = {}
			for _, key in
				{ "tradeHistory", "vip", "purchases", "pendingGrants", "vouchers", "voucherStats", "voucherHolds" }
			do
				extra[key] = ctx.PlayerData.deepCopy(profile[key])
			end
			out[p] = {
				pets = pets,
				restoreRewards = QaRewards.begin(p),
				extra = extra,
				tradeRequests = profile.settings.tradeRequests,
				policy = ctx.Perks.policy(p),
				vip = ctx.Perks.passOverrideForQA(p, "vip"),
			}
			profile.settings.tradeRequests = true
			ctx.Trade.clearForTests(p)
			ctx.RateLimit.clear(p)
			ctx.Perks.setPolicyForQA(p, false, true)
		end
		return out
	end

	-- Runs `fn` with the kill state under the test's control, then restores the live module and the players.
	local function run(fn: (ctx: Ctx) -> ())
		local ctx = setup()
		local snap = snapshot(ctx)
		local KS = ctx.KillSwitch
		local savedPorts = KS.ports()
		local savedNotify = KS.env.notify
		-- Income Rush gets a registered-looking id for the test (every offer is a placeholder until the owner
		-- registers it, and a placeholder never prompts: tests/PurchasesEngine.spec does the same)
		local promptOffer = Products.byKey.incomeRush
		local promptId = promptOffer.id
		promptOffer.id = 777301
		KS.hold(true)
		-- no store reads while the test drives the state (the config listener checks the ports it belongs to)
		KS.setPorts({
			record = function(): (boolean, any)
				return false, "held (engine test)"
			end,
			mirror = function(): (boolean, any)
				return false, "held (engine test)"
			end,
			config = function(): (boolean, any)
				return false, "held (engine test)"
			end,
		})
		KS.reset()
		KS.env.notify = function(player: Player, payload: any)
			table.insert(ctx.notes, { player = player, payload = payload })
		end
		ctx.Purchases.setPromptBackendForQA({
			product = function()
				ctx.prompts += 1
			end,
			pass = function()
				ctx.prompts += 1
			end,
		})
		local unhook = ctx.Guard.onReject(function(player: Player, remote: string, reason: string)
			table.insert(ctx.rejects, { player = player, remote = remote, reason = reason })
		end)
		local ok, err = pcall(function()
			fn(ctx)
		end)
		unhook()
		ctx.Trade.env.onStep = nil
		ctx.Trade.env.keepOpenOnPause = false
		KS.env.notify = savedNotify
		KS.setPorts(savedPorts)
		KS.reset()
		KS.hold(false)
		KS.step()
		ctx.Purchases.setPromptBackendForQA(nil)
		promptOffer.id = promptId
		ctx.PetNames.setFilterForTests(nil)
		for p, s in snap do
			ctx.Trade.clearForTests(p)
			ctx.RateLimit.clear(p)
			local profile = ctx.PlayerData.get(p)
			if profile then
				local current: { [string]: any } = table.clone(profile.pets)
				for id in current do
					if not s.pets[id] then
						ctx.Pets.remove(p, id)
					end
				end
				for key, value in s.extra do
					profile[key] = value
				end
				profile.pendingTrade = ""
				profile.settings.tradeRequests = s.tradeRequests
			end
			ctx.Purchases.releaseHoldsForQA(p)
			ctx.Perks.setPassForQA(p, "vip", s.vip)
			ctx.Perks.setPolicyForQA(p, s.policy.restrictedRandom, s.policy.paidTrading)
		end
		for _, s in snap do
			s.restoreRewards()
		end
		if not ok then
			error(err, 0)
		end
	end

	-- The switches in `on` are on (everything else off), as one newer record.
	local function set(ctx: Ctx, on: { string })
		ctx.rev += 1
		local sw: { [string]: any } = {}
		for _, id in on do
			sw[id] = { on = true, scope = "all", by = 1, reason = "engine test", at = os.time() }
		end
		assert(ctx.KillSwitch.ingest("record", true, { v = 1, rev = 1000 + ctx.rev, sw = sw }), "record not taken")
	end

	local function others(id: string): { string }
		local out = {}
		for _, d in MECHANIC_CASES do
			if d ~= id then
				table.insert(out, d)
			end
		end
		return out
	end

	-- Sends one call as player `p`: (its refusals "remote:reason" joined by spaces, the toasts `p` was sent, the
	-- last toast's reason).
	local function call(ctx: Ctx, p: Player, remote: string, ...: any): (string, number, string?)
		ctx.RateLimit.clear(p)
		table.clear(ctx.rejects)
		local args = table.pack(...)
		local toasts, last = 0, nil :: string?
		local ok, err = ctx.Guard.muted(function()
			ctx.Guard.dispatch(remote, p, table.unpack(args, 1, args.n))
		end, {
			notify = function(player: Player, payload: { [string]: any })
				if player == p then
					toasts += 1
					last = payload.reason
				end
			end,
		})
		assert(ok, err)
		local out = {}
		for _, r in ctx.rejects do
			if r.player == p then
				table.insert(out, `{r.remote}:{r.reason}`)
			end
		end
		return table.concat(out, " "), toasts, last
	end

	local function grant(ctx: Ctx, p: Player, sk: number): any
		local rec = ctx.Pets.grant(p, { sp = PetsConfig.list[1].id, sz = 1, va = "normal", sk = sk }, "thaw")
		assert(rec, "grant failed (collection full?)")
		return rec
	end

	local function place(ctx: Ctx, dist: number)
		local ra = (ctx.a.Character :: Model):GetPivot();
		(ctx.b.Character :: Model):PivotTo(ra * CFrame.new(dist, 0, 0))
		ctx.Movement.reset(ctx.b)
		ctx.Movement.reset(ctx.a)
	end

	-- A trade A -> B (both cleared first: the 5 s invite cooldown, Studio B70 F3); asserts every step worked.
	local function openTrade(ctx: Ctx)
		for _, p in { ctx.a, ctx.b } do
			ctx.Trade.clearForTests(p)
		end
		place(ctx, 6)
		local sent = call(ctx, ctx.a, "TradeInvite", ctx.b.UserId)
		assert(sent == "", `invite refused: {sent}`)
		local inv = ctx.Trade.invitesOf(ctx.b)[1]
		assert(inv, "no invite")
		local accepted = call(ctx, ctx.b, "TradeRespond", inv.id, true)
		assert(accepted == "", `accept refused: {accepted}`)
		assert(ctx.Trade.sessionOf(ctx.a) ~= nil, "no session")
	end

	local function seen(ctx: Ctx): number
		local s = ctx.Trade.sessionOf(ctx.a)
		return if s then s.offer else 0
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

	local function owners(ctx: Ctx, uid: string): string
		local out = {}
		for _, p in { ctx.a, ctx.b } do
			if ctx.PlayerData.get(p).pets[uid] then
				table.insert(out, p.Name)
			end
		end
		return table.concat(out, ",")
	end

	local function locks(ctx: Ctx, p: Player): number
		local n = 0
		for _ in ctx.Pets.tradeSet(p) do
			n += 1
		end
		return n
	end

	-- What a mechanic can change for player `p`, as one line (pets with names, Coins, the VIP claim, invites,
	-- prompts).
	local function state(ctx: Ctx, p: Player): string
		local profile = ctx.PlayerData.get(p)
		local pets = {}
		for id, rec in profile.pets do
			table.insert(pets, `{id}:{rec.sp}:{rec.stars}:{rec.nk or ""}`)
		end
		table.sort(pets)
		return `pets {table.concat(pets, ",")} coins {profile.coins} vip {profile.vip.lastDaily} invites {#ctx.Trade.invitesOf(
			ctx.b
		)} prompts {ctx.prompts}`
	end

	t.test(
		"SAFE-05-AC2 each mechanic: on, one paused refusal and toast, state unchanged; off, the work happens",
		function()
			run(function(ctx)
				local a = ctx.a
				local profile = ctx.PlayerData.get(a)
				set(ctx, {})
				ctx.PetNames.setFilterForTests(function(_player: Player, text: string): string
					return text
				end)
				ctx.Perks.setPassForQA(a, "vip", true)
				type Case = { id: string, remote: string, args: () -> { any }, prepare: () -> (), after: () -> () }
				local released = grant(ctx, a, 3)
				local trio = { grant(ctx, a, 4).id, grant(ctx, a, 4).id, grant(ctx, a, 4).id }
				local named = grant(ctx, a, 5)
				local vipExpect = 0
				local cases: { Case } = {
					{
						id = "release",
						remote = "PetAction",
						args = function()
							return { "release", { released.id } }
						end,
						prepare = function() end,
						after = function()
							t.expect(profile.pets[released.id]).toBe(nil)
						end,
					},
					{
						id = "evolve",
						remote = "PetAction",
						args = function()
							return { "evolve", trio }
						end,
						prepare = function()
							-- a valid evolve: the gate is the only thing that stops it
							t.expect((PetLogic.planEvolve(profile, trio, ctx.Pets.tradeSet(a))) ~= nil).toBe(true)
						end,
						after = function()
							for _, id in trio do
								t.expect(profile.pets[id]).toBe(nil)
							end
						end,
					},
					{
						id = "rename",
						remote = "PetRename",
						args = function()
							return { named.id, "Frosty" }
						end,
						prepare = function() end,
						after = function()
							t.expect(profile.pets[named.id].nk).toBe("Frosty")
						end,
					},
					{
						id = "shop",
						remote = "ShopAction",
						args = function()
							return { "buy", "incomeRush" }
						end,
						prepare = function()
							ctx.Purchases.releaseHoldsForQA(a)
						end,
						after = function()
							t.expect(ctx.prompts).toBe(1)
						end,
					},
					{
						id = "vipDaily",
						remote = "ShopAction",
						args = function()
							return { "vipDaily" }
						end,
						prepare = function()
							profile.vip.lastDaily = 0 -- claimable
							local amount = ctx.VipDaily.amount(a)
							local promise = ctx.VipDaily.promiseOf(a)
							local now = os.time()
							if
								promise
								and now - promise.at >= 0
								and now - promise.at <= ctx.VipDaily.PROMISE_SECONDS
							then
								amount = math.max(amount, promise.n)
							end
							vipExpect = amount
						end,
						after = function()
							t.expect(profile.vip.lastDaily > 0).toBe(true)
						end,
					},
					{
						id = "trade",
						remote = "TradeInvite",
						args = function()
							return { ctx.b.UserId }
						end,
						prepare = function()
							ctx.Trade.clearForTests(a)
							ctx.Trade.clearForTests(ctx.b)
							place(ctx, 6)
						end,
						after = function()
							t.expect(#ctx.Trade.invitesOf(ctx.b)).toBe(1)
							ctx.Trade.clearForTests(a)
							ctx.Trade.clearForTests(ctx.b)
						end,
					},
				}
				for _, c in cases do
					-- on: one `paused` refusal, one toast, nothing changed
					set(ctx, { c.id })
					c.prepare()
					ctx.prompts = 0
					local before = state(ctx, a)
					local got, toasts, reason = call(ctx, a, c.remote, table.unpack(c.args()))
					t.expect(`{c.id}: {got}`).toBe(`{c.id}: {c.remote}:paused`)
					t.expect(`{c.id}: {toasts} toast {reason}`).toBe(`{c.id}: 1 toast paused`)
					t.expect(`{c.id}: {state(ctx, a)}`).toBe(`{c.id}: {before}`)
					-- off, with every other mechanic switch on: no refusal, no toast, the work happens
					set(ctx, others(c.id))
					c.prepare()
					ctx.prompts = 0
					local coins = profile.coins
					got, toasts = call(ctx, a, c.remote, table.unpack(c.args()))
					t.expect(`{c.id} off: {got} {toasts}`).toBe(`{c.id} off:  0`)
					c.after()
					if c.id == "vipDaily" then
						t.expect(profile.coins).toBe(coins + vipExpect)
					end
				end
			end)
		end
	)

	t.test(
		"SAFE-05-AC2 trade: every step refuses on a live window and a pending invite; decline and Cancel work",
		function()
			run(function(ctx)
				local a, b = ctx.a, ctx.b
				set(ctx, {})
				local a1 = grant(ctx, a, 2)
				local b1 = grant(ctx, b, 2)
				-- a pending invite while the switch goes on (windows kept open: each step's own gate is tested)
				ctx.Trade.clearForTests(a)
				ctx.Trade.clearForTests(b)
				place(ctx, 6)
				t.expect((call(ctx, a, "TradeInvite", b.UserId))).toBe("")
				ctx.Trade.env.keepOpenOnPause = true
				set(ctx, { "trade" })
				local inv = ctx.Trade.invitesOf(b)[1]
				t.expect(inv ~= nil).toBe(true)
				local got, toasts = call(ctx, b, "TradeRespond", inv.id, true)
				t.expect(`accept: {got} {toasts}`).toBe("accept: TradeRespond:paused 1")
				t.expect(#ctx.Trade.invitesOf(b)).toBe(1) -- the invite is still there
				t.expect(ctx.Trade.sessionOf(b)).toBe(nil)
				got, toasts = call(ctx, b, "TradeRespond", inv.id, false)
				t.expect(`decline: {got} {toasts}`).toBe("decline:  0")
				t.expect(#ctx.Trade.invitesOf(b)).toBe(0)
				-- a live window: the first offers succeed, then every step refuses and changes nothing
				set(ctx, {})
				openTrade(ctx)
				t.expect((call(ctx, a, "TradeSetOffer", { a1.id }))).toBe("")
				t.expect((call(ctx, b, "TradeSetOffer", { b1.id }))).toBe("")
				local s = ctx.Trade.sessionOf(a)
				t.expect(s.sides[1].offer[1]).toBe(a1.id)
				t.expect(s.sides[2].offer[1]).toBe(b1.id)
				t.expect(ctx.Pets.isTradeLocked(a, a1.id)).toBe(true)
				set(ctx, { "trade" })
				t.expect(ctx.Trade.sessionOf(a)).toBe(s)
				local function window(): string
					return `{s.state} v{s.offer} {table.concat(s.sides[1].offer, ",")}|{table.concat(
						s.sides[2].offer,
						","
					)} r{tostring(s.sides[1].ready)}{tostring(s.sides[2].ready)}`
				end
				local before = window()
				local steps: { { any } } = {
					{ "TradeSetOffer", {} },
					{ "TradeReady", true, seen(ctx) },
					{ "TradeConfirm", seen(ctx) },
					{ "TradeInvite", b.UserId },
				}
				for _, step in steps do
					local remote = step[1] :: string
					got, toasts = call(ctx, a, remote, select(2, table.unpack(step)))
					t.expect(`{remote}: {got} {toasts}`).toBe(`{remote}: {remote}:paused 1`)
					t.expect(`{remote}: {window()}`).toBe(`{remote}: {before}`)
				end
				-- Cancel is never paused: the window closes and the offers unlock
				got, toasts = call(ctx, a, "TradeCancel")
				t.expect(`cancel: {got} {toasts}`).toBe("cancel:  0")
				t.expect(ctx.Trade.sessionOf(a)).toBe(nil)
				t.expect(locks(ctx, a) + locks(ctx, b)).toBe(0)
				-- the live game: turning the switch on closes an open window with nothing moved
				ctx.Trade.env.keepOpenOnPause = false
				set(ctx, {})
				openTrade(ctx)
				t.expect((call(ctx, a, "TradeSetOffer", { a1.id }))).toBe("")
				t.expect((call(ctx, b, "TradeSetOffer", { b1.id }))).toBe("")
				set(ctx, { "trade" }) -- onChanged -> Trade.pauseAll
				t.expect(ctx.Trade.sessionOf(a)).toBe(nil)
				t.expect(ctx.Trade.sessionOf(b)).toBe(nil)
				t.expect(owners(ctx, a1.id)).toBe(a.Name)
				t.expect(owners(ctx, b1.id)).toBe(b.Name)
				t.expect(locks(ctx, a) + locks(ctx, b)).toBe(0)
				-- off again: a new trade opens (openTrade clears the invite cooldown first: Studio B70 F3)
				set(ctx, {})
				openTrade(ctx)
				t.expect(ctx.Trade.sessionOf(b) ~= nil).toBe(true)
			end)
		end
	)

	t.test(
		"SAFE-05-AC2 trade commit: paused before the lock nothing moves; paused after the decision it settles once",
		function()
			run(function(ctx)
				local a, b = ctx.a, ctx.b
				local pa, pb = ctx.PlayerData.get(a), ctx.PlayerData.get(b)
				local function countdown(give: any, take: any)
					openTrade(ctx)
					t.expect((call(ctx, a, "TradeSetOffer", { give.id }))).toBe("")
					t.expect((call(ctx, b, "TradeSetOffer", { take.id }))).toBe("")
					for _, p in { a, b } do
						t.expect((call(ctx, p, "TradeReady", true, seen(ctx)))).toBe("")
					end
					for _, p in { a, b } do
						t.expect((call(ctx, p, "TradeConfirm", seen(ctx)))).toBe("")
					end
					t.expect(ctx.Trade.sessionOf(a).state).toBe("countdown")
				end
				local function settled(): boolean
					return ctx.Trade.sessionOf(a) == nil
						and ctx.Trade.sessionOf(b) == nil
						and ctx.Trade.isResolving(a) == nil
						and ctx.Trade.isResolving(b) == nil
				end
				-- 1) the switch goes on at the commit's last check, before any lock or write
				set(ctx, {})
				local a1, b1 = grant(ctx, a, 2), grant(ctx, b, 2)
				local writes = ctx.TradeStore.writes()
				local history = { #pa.tradeHistory, #pb.tradeHistory }
				local steps: { string } = {}
				ctx.Trade.env.onStep = function(name: string)
					table.insert(steps, name)
					if name == "beforeLock" then
						set(ctx, { "trade" })
					end
				end
				countdown(a1, b1)
				t.expect(waitFor(settled, TradeLogic.COUNTDOWN + 20)).toBe(true)
				t.expect(table.concat(steps, ",")).toBe("beforeLock") -- TradeJournal.commit never ran
				t.expect(ctx.TradeStore.writes()).toBe(writes)
				t.expect(owners(ctx, a1.id)).toBe(a.Name)
				t.expect(owners(ctx, b1.id)).toBe(b.Name)
				t.expect(`{pa.pendingTrade}|{pb.pendingTrade}`).toBe("|")
				t.expect(locks(ctx, a) + locks(ctx, b)).toBe(0)
				t.expect(`{#pa.tradeHistory},{#pb.tradeHistory}`).toBe(`{history[1]},{history[2]}`)
				-- 2) the switch goes on right after the ledger decided: the trade settles exactly once
				ctx.Trade.env.onStep = nil
				set(ctx, {})
				local a2, b2 = grant(ctx, a, 6), grant(ctx, b, 6)
				writes = ctx.TradeStore.writes()
				local tradesA, tradesB = pa.stats.trades, pb.stats.trades
				table.clear(steps)
				ctx.Trade.env.onStep = function(name: string)
					table.insert(steps, name)
					if name == "decided" then
						set(ctx, { "trade" }) -- Trade.pauseAll leaves a committing trade alone
					end
				end
				countdown(a2, b2)
				t.expect(waitFor(function(): boolean
					return settled() and pa.pendingTrade == "" and pb.pendingTrade == ""
				end, TradeLogic.COUNTDOWN + 30)).toBe(true)
				t.expect(steps[1]).toBe("beforeLock")
				t.expect(table.find(steps, "decided") ~= nil).toBe(true)
				t.expect(ctx.TradeStore.writes()).toBe(writes + 1) -- one decision
				t.expect(owners(ctx, a2.id)).toBe(b.Name) -- moved once, to the other side only
				t.expect(owners(ctx, b2.id)).toBe(a.Name)
				t.expect(`{pa.stats.trades - tradesA},{pb.stats.trades - tradesB}`).toBe("1,1")
				t.expect(locks(ctx, a) + locks(ctx, b)).toBe(0)
				-- the switch is on now: the next invite is refused
				ctx.Trade.clearForTests(a)
				place(ctx, 6)
				t.expect((call(ctx, a, "TradeInvite", b.UserId))).toBe("TradeInvite:paused")
			end)
		end
	)

	t.test(
		"SAFE-05-AC2 income: each source withheld exactly, the others pay, one notice; receipts still granted",
		function()
			run(function(ctx)
				local a = ctx.a
				local profile = ctx.PlayerData.get(a)
				local function withheld(source: string): number
					local win = ctx.Journal.coinWindow(a.UserId)
					local wh = win and win.d and win.d.wh
					return if type(wh) == "table" and type(wh[source]) == "number" then wh[source] else 0
				end
				-- each read pair runs in one Coins window (no yield between them; never in a minute's last 5 s)
				local function inOneWindow()
					local left = 60 - os.time() % 60
					if left <= 5 then
						task.wait(left + 0.5)
					end
				end
				for i, source in SOURCES do
					local id = `src.{source}`
					set(ctx, { id })
					local notes0 = #ctx.notes
					inOneWindow()
					local coins, earned, held = profile.coins, profile.stats.coinsEarned, withheld(source)
					local unchanged, withheldCredit = ctx.Wallet.add(a, 10 + i, source, "engine")
					t.expect(`{source}: {unchanged}`).toBe(`{source}: {coins}`)
					t.expect(withheldCredit).toBe(0)
					t.expect(`{source}: {ctx.Wallet.add(a, 3, source, "engine")}`).toBe(`{source}: {coins}`)
					t.expect(`{source}: coins {profile.coins} earned {profile.stats.coinsEarned}`)
						.toBe(`{source}: coins {coins} earned {earned}`)
					t.expect(`{source}: wh +{withheld(source) - held}`).toBe(`{source}: wh +{13 + i}`)
					t.expect(`{source}: notices {#ctx.notes - notes0}`).toBe(`{source}: notices 1`)
					t.expect(ctx.notes[#ctx.notes].payload.what).toBe("income")
					-- the six other sources pay exactly
					for _, other in SOURCES do
						if other ~= source then
							local c = profile.coins
							local balance, credited = ctx.Wallet.add(a, 4, other, "engine")
							t.expect(`{source}/{other}: {balance}`).toBe(`{source}/{other}: {c + 4}`)
							t.expect(credited).toBe(4)
						end
					end
				end
				-- `shop` and every source on: prompts stop, a Coin Pack receipt is still granted, once
				local all = { "shop" }
				for _, source in SOURCES do
					table.insert(all, `src.{source}`)
				end
				set(ctx, all)
				ctx.Purchases.releaseHoldsForQA(a)
				ctx.prompts = 0
				local got, toasts = call(ctx, a, "ShopAction", "buy", "incomeRush")
				t.expect(`{got} {toasts} prompts {ctx.prompts}`).toBe("ShopAction:paused 1 prompts 0")
				local offer = Products.byKey.coinsS
				local productId = ctx.Purchases.testProductIdForQA("coinsS")
				local before = profile.vouchers.coinsS or 0
				local info = {
					PurchaseId = `ks-{a.UserId}-{math.floor(os.clock() * 1000)}`,
					PlayerId = a.UserId,
					ProductId = productId,
					PlaceIdWherePurchased = game.PlaceId,
					CurrencySpent = offer.price,
					CurrencyType = Enum.CurrencyType.Robux,
				}
				local coins = profile.coins
				-- the callback Purchases.start sets as MarketplaceService.ProcessReceipt
				t.expect(ctx.Purchases.processReceipt(info)).toBe(Enum.ProductPurchaseDecision.PurchaseGranted)
				t.expect(profile.coins).toBe(coins)
				t.expect(profile.vouchers.coinsS).toBe(before + 1)
				-- Roblox delivers the same receipt again: granted, paid once
				t.expect(ctx.Purchases.processReceipt(info)).toBe(Enum.ProductPurchaseDecision.PurchaseGranted)
				t.expect(profile.coins).toBe(coins)
				t.expect(profile.vouchers.coinsS).toBe(before + 1)
				-- off: the prompt opens and Catch pays again
				set(ctx, {})
				ctx.Purchases.releaseHoldsForQA(a)
				ctx.prompts = 0
				got, toasts = call(ctx, a, "ShopAction", "buy", "incomeRush")
				t.expect(`{got} {toasts} prompts {ctx.prompts}`).toBe(" 0 prompts 1")
				local now = profile.coins
				t.expect(ctx.Wallet.add(a, 2, "Catch", "Common")).toBe(now + 2)
			end)
		end
	)

	t.test(
		"SAFE-05-AC3 the live read loop: failing reads hold trade, the mirror poll recovers, failures hold",
		function()
			run(function(ctx)
				local KS = ctx.KillSwitch
				local a, b = ctx.a, ctx.b
				local mode = "fail"
				local answer: any = { v = 1, rev = 5000, sw = {} }
				local calls = { record = 0, mirror = 0, config = 0 }
				local function port(kind: string): () -> (boolean, any)
					return function(): (boolean, any)
						calls[kind] += 1
						-- only the mirror ever answers: MessagingService and the record poll play no part
						if mode == "fail" or kind ~= "mirror" then
							return false, "down (engine test)"
						end
						return true, answer
					end
				end
				KS.setPorts({ record = port("record"), mirror = port("mirror"), config = port("config") })
				KS.reset()
				KS.hold(false) -- the live loop (Systems/KillSwitch.start, one step a second) runs the reads
				task.wait(3)
				t.expect(`{calls.record >= 1} {calls.mirror >= 1} {calls.config >= 1}`).toBe("true true true")
				t.expect(KS.known()).toBe(false)
				-- trade is held with the startup text while income and pet grants run
				ctx.Trade.clearForTests(a)
				place(ctx, 6)
				local got, toasts, reason = call(ctx, a, "TradeInvite", b.UserId)
				t.expect(`{got} {toasts}`).toBe("TradeInvite:starting 1")
				t.expect(UiText.reason[reason or ""]).toBe("Trading is starting up.")
				t.expect(#ctx.Trade.invitesOf(b)).toBe(0)
				local coins = ctx.PlayerData.get(a).coins
				t.expect(ctx.Wallet.add(a, 5, "Catch", "Common")).toBe(coins + 5)
				t.expect(grant(ctx, a, 1) ~= nil).toBe(true)
				t.expect(#ctx.notes).toBe(0)
				-- the mirror answers: within the 10 s budget the hold ends
				mode = "good"
				t.expect(waitFor(function(): boolean
					return KS.known()
				end, 12)).toBe(true)
				t.expect(KS.refusal("trade")).toBe(nil)
				ctx.Trade.clearForTests(a)
				ctx.Trade.clearForTests(b)
				place(ctx, 6)
				t.expect((call(ctx, a, "TradeInvite", b.UserId))).toBe("")
				t.expect(#ctx.Trade.invitesOf(b)).toBe(1)
				-- every read fails again: the state read holds
				mode = "fail"
				local failures = KS.state().failures.mirror
				task.wait(12)
				t.expect(KS.state().failures.mirror > failures).toBe(true)
				t.expect(KS.known()).toBe(true)
				t.expect(KS.refusal("trade")).toBe(nil)
				-- MessagingService off: a switch reaches the server through the mirror poll within 10 s
				answer = {
					v = 1,
					rev = 5001,
					sw = { trade = { on = true, scope = "all", by = 1, reason = "engine test", at = os.time() } },
				}
				mode = "good"
				local started = os.clock()
				t.expect(waitFor(function(): boolean
					return KS.refusal("trade") == "paused"
				end, 12)).toBe(true)
				t.expect(os.clock() - started <= 10).toBe(true)
				KS.hold(true)
			end)
		end
	)
end
