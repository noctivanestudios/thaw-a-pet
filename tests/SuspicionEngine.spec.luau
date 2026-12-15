--!strict
-- SAFE-03 engine specs (AC2, AC3 in the server): two real players in one Studio test server (Test > Clients and
-- Servers, 2 players). Run inside the live server: ServerStorage.QA:Invoke("runTests", -1, "SuspicionEngine", -2)
-- (t.skip without two loaded players). Calls arrive through the real Guard pipelines (Guard.dispatch, exactly as
-- a client's call would), movement through the real Movement.check, the hooks are the live ones. Five minutes
-- of play run on a fake clock shared by Movement and Suspicion (Movement.env.clock, Suspicion.env.now/clock),
-- driven without yielding so the engine's physics never moves the character in between. Every test restores
-- the clocks, the store mode and the records, and re-joins every player (Studio: memory only again).
-- Expected numbers are literals from the spec (GAME_SPEC §4 Security, rev 166), never read from Config.

local HttpService = game:GetService("HttpService")
local QaTarget = require(script.Parent.QaTarget) :: any
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Server = ServerScriptService:WaitForChild("Server")
local Systems = Server:WaitForChild("Systems")

type Ctx = {
	a: Player,
	b: Player,
	PlayerData: any,
	Suspicion: any,
	SuspicionLogic: any,
	StorePort: any,
	Guard: any,
	RateLimit: any,
	Trade: any,
	Movement: any,
	QA: any,
	rejects: { { player: Player, remote: string, reason: string, class: string } },
	cases: { any },
	tiers: { { player: Player, tier: string } },
	fake: { now: number, clk: number },
	start: { [Player]: CFrame },
}

local TIERS = { Pending = true, Unknown = true, None = true, Standard = true, Full = true }

return function(t: any)
	local counting: Player? = nil
	local returnsSeen = 0
	local listening = false

	local function setup(): Ctx
		local list = QaTarget.participants()
		if not RunService:IsRunning() or not RunService:IsStudio() or #list ~= 2 or #Players:GetPlayers() ~= 2 then
			t.skip("needs an isolated Studio server with exactly both named players")
		end
		local PlayerData = require(Server:WaitForChild("Data"):WaitForChild("PlayerData")) :: any
		local a, b = list[1], list[2]
		if not PlayerData.get(a) or not PlayerData.get(b) or not a.Character or not b.Character then
			t.skip("needs two loaded players with characters")
		end
		local ctx: Ctx = {
			a = a,
			b = b,
			PlayerData = PlayerData,
			Suspicion = require(Systems:WaitForChild("Suspicion")) :: any,
			SuspicionLogic = require(Server:WaitForChild("Logic"):WaitForChild("SuspicionLogic")) :: any,
			StorePort = require(Server.Data:WaitForChild("StorePort")) :: any,
			Guard = require(Server:WaitForChild("Net"):WaitForChild("Guard")) :: any,
			RateLimit = require(Server.Net:WaitForChild("RateLimit")) :: any,
			Trade = require(Systems:WaitForChild("Trade")) :: any,
			Movement = require(Systems:WaitForChild("Movement")) :: any,
			QA = require(Systems:WaitForChild("QA")) :: any,
			rejects = {},
			cases = {},
			tiers = {},
			fake = { now = os.time(), clk = os.clock() },
			start = {},
		}
		for _, p in { a, b } do
			PlayerData.markQA(p)
			PlayerData.get(p).settings.tradeRequests = true
			ctx.Trade.clearForTests(p)
			ctx.RateLimit.clear(p)
			ctx.start[p] = (p.Character :: Model):GetPivot()
		end
		return ctx
	end

	-- Runs `fn` with the test's store mode (`mode`, see Suspicion.setTestMode) and, unless `real`, the fake
	-- clock; then restores everything the live server had.
	local function run(mode: any, real: boolean, fn: (ctx: Ctx) -> ())
		local ctx = setup()
		local S, M = ctx.Suspicion, ctx.Movement
		local savedEnv = table.clone(S.env)
		local savedClock = M.env.clock
		if not real then
			S.env.now = function(): number
				return ctx.fake.now
			end
			S.env.clock = function(): number
				return ctx.fake.clk
			end
			M.env.clock = function(): number
				return ctx.fake.clk
			end
		end
		S.setTestMode(mode)
		S.reset({ ctx.a, ctx.b })
		for _, p in { ctx.a, ctx.b } do
			if p.Parent == Players then
				S.join(p)
			end
		end
		local offReject = ctx.Guard.onReject(
			function(p: Player, remote: string, reason: string, _n: number, class: string)
				table.insert(ctx.rejects, { player = p, remote = remote, reason = reason, class = class })
			end
		)
		local offCase = S.onCase(function(p: Player, c: any)
			table.insert(ctx.cases, { player = p, case = c })
		end)
		local offTier = S.onTier(function(p: Player, tier: string)
			table.insert(ctx.tiers, { player = p, tier = tier })
		end)
		local inbox = require(Systems:WaitForChild("AdminInbox")) :: any
		local previous = inbox.auditPort()
		local sec = ctx.PlayerData.get(ctx.a).sec
		if mode and mode.effects then
			assert(ctx.PlayerData.USE_MOCK, "Effects fixture requires Mock")
			inbox.setPort(ctx.StorePort.memory("qa-hard-audit"))
			ctx.PlayerData.get(ctx.a).sec = { items = {} }
		end
		local ok, err = pcall(function()
			fn(ctx)
		end)
		if mode and mode.effects then
			ctx.PlayerData.get(ctx.a).sec = sec
			inbox.setPort(previous)
		end
		offReject()
		offCase()
		offTier()
		for k, v in savedEnv do
			S.env[k] = v
		end
		M.env.clock = savedClock
		S.setTestMode(nil)
		S.reset({ ctx.a, ctx.b })
		for _, p in { ctx.a, ctx.b } do
			if p.Parent == Players then
				S.join(p)
			end
		end
		for _, p in { ctx.a, ctx.b } do
			ctx.Trade.clearForTests(p)
			ctx.RateLimit.clear(p)
			local c = p.Character
			if c and p.Parent == Players then
				c:PivotTo(ctx.start[p] or c:GetPivot())
				M.reset(p) -- tracks, movedAt and placedAt on the real clock again
			end
		end
		if not ok then
			error(err, 0)
		end
	end

	local function advance(ctx: Ctx, dt: number)
		ctx.fake.now += dt
		ctx.fake.clk += dt
	end

	-- Sends one call as player `p` (a fresh rate bucket); returns its refusals as "remote:reason:class".
	local function call(ctx: Ctx, p: Player, remote: string, ...: any): { string }
		ctx.RateLimit.clear(p)
		table.clear(ctx.rejects)
		ctx.Guard.dispatch(remote, p, ...)
		local out = {}
		for _, r in ctx.rejects do
			if r.player == p then
				table.insert(out, `{r.remote}:{r.reason}:{r.class}`)
			end
		end
		return out
	end

	local function openTrade(ctx: Ctx)
		local ra = (ctx.a.Character :: Model):GetPivot();
		(ctx.b.Character :: Model):PivotTo(ra * CFrame.new(6, 0, 0))
		ctx.Movement.reset(ctx.b)
		ctx.Movement.reset(ctx.a)
		call(ctx, ctx.a, "TradeInvite", ctx.b.UserId)
		local inv = ctx.Trade.invitesOf(ctx.b)[1]
		assert(inv, `no invite: {ctx.Trade.rejections(ctx.a)[#ctx.Trade.rejections(ctx.a)]}`)
		call(ctx, ctx.b, "TradeRespond", inv.id, true)
		assert(ctx.Trade.sessionOf(ctx.a) ~= nil, "no session")
	end

	-- `seconds` of fake time for player a: each second a moves `speedX` x its walk speed (back and forth, so
	-- it stays by the spawn), the real Movement.check judges it, and every `forgeEvery` s it offers a pet uid it
	-- does not own (TradeSetOffer). Never yields. Returns the returns counted by Movement and the forge calls.
	local function drive(ctx: Ctx, seconds: number, speedX: number, forgeEvery: number?): (number, number)
		local a = ctx.a
		local M = ctx.Movement
		M.reset(a)
		local returns, forged = 0, 0
		counting = a
		returnsSeen = 0
		if not listening then
			-- one listener per spec load: Movement.onReturned has no unsubscribe
			listening = true
			M.onReturned(function(p: Player, why: string)
				if p == counting and why == "movement" then
					returnsSeen += 1
				end
			end)
		end
		for s = 1, seconds do
			advance(ctx, 1)
			local c = a.Character :: Model
			local walk = M.walkSpeed(a)
			local dir = if s % 2 == 0 then 1 else -1
			c:PivotTo(c:GetPivot() + Vector3.new(dir * walk * speedX, 0, 0))
			M.check(a)
			if forgeEvery and s % forgeEvery == 0 then
				forged += 1
				call(ctx, a, "TradeSetOffer", { `qa-forged-uid-{forged}` })
			end
			ctx.Suspicion.step()
		end
		counting = nil
		returns = returnsSeen
		return returns, forged
	end

	local function round(x: number): number
		return math.floor(x + 0.5)
	end

	local function pointsOf(rec: any): { [string]: number }
		local out: { [string]: number } = {}
		for _, e in rec.log do
			out[e.s] = (out[e.s] or 0) + e.p
		end
		return out
	end

	t.test("SAFE-03-AC2 engine: live ping and DeviceTrustLevel read; a real server hitch is seen", function()
		run({}, true, function(ctx)
			local S = ctx.Suspicion
			local a = ctx.a
			local ping = S.env.ping(a)
			t.expect(`ping {typeof(ping)}`).toBe("ping number")
			t.expect(ping == ping and ping >= 0 and ping < 5).toBe(true)
			local trust = S.env.trust(a)
			t.expect(`trust {trust} known {TIERS[trust] == true}`).toBe(`trust {trust} known true`)
			-- the trust level is context only: a None player scores exactly what a Full one would
			S.env.sincePlaced = function(_p: Player): number?
				return 60
			end
			S.env.trust = function(_p: Player): string?
				return "None"
			end
			S.reset({ ctx.a, ctx.b })
			S.join(a)
			S.fromRefusal(a, "TradeSetOffer", "not owned", 1, "forge")
			t.expect(S.snapshot(a).score).toBe(4)
			-- a frame over 0.25 s on this server: move signals wait 3 s
			RunService.Heartbeat:Wait()
			local t0 = os.clock()
			local spins = 0
			while os.clock() - t0 < 0.3 do
				spins += 1 -- busy: a real server hitch
			end
			t.expect(spins > 0).toBe(true)
			local longest = 0
			for _ = 1, 3 do
				local dt = RunService.Heartbeat:Wait()
				longest = math.max(longest, dt)
				if S.hitching() then
					break
				end
			end
			print(`[SuspicionEngine] ping {ping}, longest frame {longest}, hitch {S.hitching()}`)
			t.expect(S.hitching()).toBe(true)
			S.fromSample(a, 500, 16, 0.2)
			t.expect(S.snapshot(a).score).toBe(4)
			task.wait(3.2)
			t.expect(S.hitching()).toBe(false)
			S.fromSample(a, 500, 16, 0.2)
			t.expect(round(S.snapshot(a).score)).toBe(10)
		end)
	end)

	t.test(
		"SAFE-03-AC2 engine: the 10 s spawn grace follows a real respawn and server moves, not corrections",
		function()
			run({}, true, function(ctx)
				local S, M = ctx.Suspicion, ctx.Movement
				local a = ctx.a
				local added = false
				local conn = a.CharacterAdded:Connect(function()
					added = true
				end)
				assert(require(Systems.CharacterSpawn).load(a), "pen respawn failed")
				local waited = 0
				while (not added or M.sincePlaced(a) == nil or (M.sincePlaced(a) :: number) > 5) and waited < 10 do
					waited += task.wait(0.1)
				end
				conn:Disconnect()
				ctx.start[a] = (a.Character :: Model):GetPivot()
				local since = M.sincePlaced(a)
				t.expect(`respawned {added} grace {since ~= nil and since < 5}`).toBe("respawned true grace true")
				S.fromSample(a, 500, 16, 0.2)
				t.expect(S.snapshot(a).score).toBe(0)
				-- 10.5 s later (a shifted Movement clock): counted (after any hitch the respawn caused)
				local w = 0
				while S.hitching() and w < 5 do
					w += task.wait(0.2)
				end
				M.env.clock = function(): number
					return os.clock() + 10.5
				end
				t.expect((M.sincePlaced(a) :: number) >= 10).toBe(true)
				S.fromSample(a, 500, 16, 0.2)
				t.expect(S.snapshot(a).score).toBe(6)
				-- an R21 return is a correction: it is counted and does not start a new grace
				local r = (a.Character :: Model):GetPivot().Position
				t.expect(M.returnTo(a, r, "movement")).toBe(true)
				t.expect((M.sincePlaced(a) :: number) >= 10).toBe(true)
				t.expect(S.snapshot(a).score).toBe(8)
				-- a server move (QA teleport, zone exit) starts one
				M.reset(a)
				t.expect((M.sincePlaced(a) :: number) < 1).toBe(true)
				S.fromSample(a, 500, 16, 0.2)
				t.expect(S.snapshot(a).score).toBe(8)
			end)
		end
	)

	t.test(
		"SAFE-03-AC2 engine: stale, error, paused and rate refusals through Guard add nothing; forge and args do",
		function()
			run({}, false, function(ctx)
				local S = ctx.Suspicion
				local a = ctx.a
				openTrade(ctx)
				local seen: { string } = {}
				for _, r in call(ctx, a, "TradeRespond", "qa-no-such-invite", false) do
					table.insert(seen, r)
				end
				ctx.Guard.reject(a, "TradeSetOffer", "error")
				ctx.Guard.reject(a, "TradeInvite", "paused")
				table.insert(seen, `error:{ctx.Guard.classOf("TradeSetOffer", "error")}`)
				table.insert(seen, `paused:{ctx.Guard.classOf("TradeInvite", "paused")}`)
				-- a flood of honest (empty) offers in one frame: rate refusals and one rate window
				ctx.RateLimit.clear(a)
				table.clear(ctx.rejects)
				for _ = 1, 40 do
					ctx.Guard.dispatch("TradeSetOffer", a, {})
				end
				local rate = 0
				for _, r in ctx.rejects do
					if r.class == "rate" then
						rate += 1
					end
				end
				t.expect(`stale and others {table.concat(seen, " ")}`)
					.toBe("stale and others TradeRespond:invite gone:stale error:error paused:paused")
				t.expect(rate >= 1).toBe(true)
				local snap = S.snapshot(a)
				t.expect(`score {snap.score} counts {snap.counts["net.flood"]}`).toBe("score 0 counts nil")
				-- a forged uid and a malformed offer: net.forge 4 and net.args 1
				t.expect(table.concat(call(ctx, a, "TradeSetOffer", { "qa-forged-uid" }), " "))
					.toBe("TradeSetOffer:not owned:forge")
				t.expect(table.concat(call(ctx, a, "TradeSetOffer", 5), " ")).toBe("TradeSetOffer:args:args")
				snap = S.snapshot(a)
				t.expect(`{snap.score} {snap.counts["net.forge"]} {snap.counts["net.args"]}`).toBe("5 1 1")
			end)
		end
	)

	t.test("SAFE-03-AC2 engine: 5 minutes of honest walking judged by Movement adds nothing", function()
		run({}, false, function(ctx)
			local S = ctx.Suspicion
			local returns = drive(ctx, 300, 1, nil)
			local snap = S.snapshot(ctx.a)
			t.expect(`returns {returns} score {snap.score} tier {snap.tier}`).toBe("returns 0 score 0 tier none")
		end)
	end)

	t.test("SAFE-03-AC3 engine (Studio mode): forged offers and 2x speed for 5 minutes stay in memory", function()
		run(nil, false, function(ctx)
			local S = ctx.Suspicion
			local a = ctx.a
			t.expect(S.mode()).toBe("memory")
			openTrade(ctx)
			local returns, forged = drive(ctx, 300, 2, 30)
			t.expect(`forged {forged} returned {returns >= 20}`).toBe("forged 10 returned true")
			-- QA `suspicion <userId>` shows the score
			local snap = ctx.QA.run("suspicion", a.UserId)
			t.expect(type(snap)).toBe("table")
			local pts = pointsOf(S.recordOf(a))
			t.expect(`{round(snap.score)} {snap.tier} {snap.mode} {snap.writes}`).toBe("22 watch memory 0")
			t.expect(`forge {pts["net.forge"]} return {pts["move.return"]}`).toBe("forge 12 return 10")
			t.expect(`{snap.counts["net.forge"]} {snap.counts["move.return"] >= 20}`).toBe("10 true")
			-- nothing frozen, restricted or told: no effects in Studio mode; both still here, the trade still open
			t.expect(`cases {#ctx.cases} tiers {#ctx.tiers}`).toBe("cases 0 tiers 0")
			t.expect(`{a.Parent == Players} {ctx.b.Parent == Players} {ctx.Trade.sessionOf(a) ~= nil}`)
				.toBe("true true true")
		end)
	end)

	t.test(
		"SAFE-03-AC3 engine (test store port): caps, S_ on the crossing and at leave, review list, no ban",
		function()
			-- a memory port that logs each write with the (fake) time of the Suspicion clock
			local writes: { { key: string, at: number } } = {}
			local ctx0 = setup()
			local inner = ctx0.StorePort.memory("ThawPet_qa_Security_v1")
			local port = table.clone(inner)
			port.update = function(key: string, fn: (any) -> any, userId: number?): boolean
				table.insert(writes, { key = key, at = ctx0.Suspicion.env.now() })
				return inner.update(key, fn, userId)
			end
			run({ port = port, effects = true }, false, function(ctx)
				local S = ctx.Suspicion
				local a = ctx.a
				local key = `S_{a.UserId}`
				t.expect(S.mode()).toBe("store")
				-- the store numbers of the spec: forge and returns rise to their caps, 22 points: watch
				openTrade(ctx)
				local start = ctx.fake.now
				drive(ctx, 300, 2, 30)
				local snap = S.snapshot(a)
				local pts = pointsOf(S.recordOf(a))
				t.expect(`{round(snap.score)} {snap.tier}`).toBe("22 watch")
				t.expect(`forge {pts["net.forge"]} return {pts["move.return"]}`).toBe("forge 12 return 10")
				local stored = port.dump()[key]
				t.expect(`stored {stored ~= nil} {stored and stored.tier}`).toBe("stored true watch")
				-- The default stream stops at watch. A server-side hard-signal fixture then exercises a
				-- default review crossing, the effect hook, and the persisted review list.
				local hard = S.signal(a, "trade.anomaly", { ref = "fixture-case" })
				t.expect(hard ~= nil and hard.to == "review" and hard.restrict == false).toBe(true)
				for _ = 1, 60 do
					advance(ctx, 1)
					S.step()
				end
				stored = port.dump()[key]
				t.expect(stored.tier).toBe("review")
				t.expect(#stored.cases).toBe(1)
				t.expect(#ctx.cases).toBe(1)
				local defaultEntries = port.dump().review.list
				t.expect(defaultEntries[#defaultEntries].u).toBe(a.UserId)
				t.expect(defaultEntries[#defaultEntries].t).toBe("review")

				local inbox = require(Systems:WaitForChild("AdminInbox")) :: any
				local audit = require(Server.Data:WaitForChild("AdminAudit")) :: any
				local profile = ctx.PlayerData.get(a)
				local caseId = stored.cases[1].id
				t.expect(profile.sec.tradeBlock.c).toBe(caseId)
				t.expect(profile.sec.tradeBlock.r).toBe("trade.anomaly")
				local ok, auditEntries = audit.read(inbox.auditPort(), a.UserId)
				t.expect(ok).toBe(true)
				local matched = 0
				for _, e in auditEntries do
					if e.phase == "applied" and e.by == 0 and e.act.k == "freeze" and e.act.caseId == caseId then
						matched += 1
					end
				end
				t.expect(matched).toBe(1)
				local released = inbox.apply(
					a,
					profile,
					{ k = "freeze", scope = "account", on = false, caseId = caseId },
					"qa-reset",
					"Reset fixture"
				)
				t.expect(released.ok).toBe(true)
				ctx.Trade.clearForTests(a)
				ctx.Trade.clearForTests(ctx.b)
				openTrade(ctx)

				-- Separately verify a lower threshold applied through live tuning from a fresh record.
				local tuned =
					ctx.QA.run("suspicion", "tune", HttpService:JSONEncode({ tiers = { watch = 10, review = 20 } }))
				t.expect(`tuned {tuned.ok}`).toBe("tuned true")
				port.remove(key)
				port.remove("review")
				table.clear(writes)
				table.clear(ctx.tiers)
				table.clear(ctx.cases)
				S.reset({ ctx.a, ctx.b })
				S.setTuning(HttpService:JSONEncode({ tiers = { watch = 10, review = 20 } }))
				S.join(a)
				S.join(ctx.b)
				start = ctx.fake.now
				drive(ctx, 300, 2, 30)
				snap = S.snapshot(a)
				t.expect(`{round(snap.score)} {snap.tier}`).toBe("22 review")
				stored = port.dump()[key]
				t.expect(`{stored.tier} {round(stored.sc)}`).toBe("review 22")
				local review = port.dump().review
				local listed = false
				local entries: { any } = (review and review.list) or {}
				for _, e in entries do
					if e.u == a.UserId and e.t == "review" then
						listed = true
					end
				end
				t.expect(`review list holds the player {listed}`).toBe("review list holds the player true")
				-- effects heard (the test port behaves as live): watch then review; no case (no hard signal)
				local tiers = {}
				for _, e in ctx.tiers do
					if e.player == a then
						table.insert(tiers, e.tier)
					end
				end
				t.expect(`{table.concat(tiers, " ")} cases {#ctx.cases}`).toBe("watch review cases 0")
				-- 5 malformed offers (net.args 5) and the player leaves: written once more, 60 s after the last
				for _ = 1, 5 do
					call(ctx, a, "TradeSetOffer", 5)
				end
				S.leave(a)
				for _ = 1, 70 do
					advance(ctx, 1)
					S.step()
				end
				stored = port.dump()[key]
				t.expect(`leave write {stored.cnt["net.args"]}`).toBe("leave write 5")
				-- never twice in 60 s; at least the crossings and the leave
				local last: number? = nil
				local count, gapsOk = 0, true
				for _, w in writes do
					if w.key == key then
						count += 1
						if last and w.at - last < 60 then
							gapsOk = false
						end
						last = w.at
					end
				end
				t.expect(`writes {count >= 2} gaps {gapsOk} span {(last :: number) - start <= 370}`)
					.toBe("writes true gaps true span true")
				-- the next session reads the stored record
				S.join(a)
				snap = S.snapshot(a)
				t.expect(`{snap.loaded} {snap.session} {snap.tier} {snap.counts["net.args"]}`).toBe("true 2 review 5")
				-- no ban, no kick: both still in the game
				t.expect(`{a.Parent == Players} {ctx.b.Parent == Players}`).toBe("true true")
			end)
		end
	)
end
