--!strict
-- SAFE-01 engine (spec rev 166, R49, §4 Security Prevention): every remote's real Guard pipeline and real
-- handler on the live QA player, with the expected outcomes from tests/SecurityDomains (literal domains,
-- budgets and identifier policy; never Net/Contracts or Net/Validate: Codex test review 2026-12-10).
--
-- Run (Studio Play, see docs/reviews/SAFE-01-tests-brief.md):
--   ServerStorage.QA:Invoke("runTests", <QA userId>, "SecurityFuzz")
-- Solo Play runs every one-player case; the two-player cases (an active trade, another player's floods and
-- answers, real foreign fixtures) FAIL in solo by design: acceptance is Clients and Servers with 2 players
-- and zero skips. A run with players but without an explicit QA target, or without the loaded players a
-- case needs, fails instead of skipping (Codex review #3); only a server with no player (Edit mode, Open
-- Cloud) skips, and the last case fails unless every case ran.
--
--   AC2  RemoteFuzz: per client-to-server remote, each probe (a well-formed call its handler refuses or
--        treats as a no-op; several per remote where the handler branches: every PetAction action, a
--        volume, a toggle and an unknown SettingSet key, both StyleEquip slots), then every corpus value
--        (tests/SecurityCorpus), every boundary of the argument's domain (SecurityDomains.boundaries:
--        limits, the identifier policy's edge code points, nested malformed lists), every omitted
--        trailing argument and extra arguments. A call outside the domain is refused "args" before the
--        handler, with the oracle's sub-reason in its log line and exactly one refusal record; a call
--        inside reaches the real handler, whose refusal (if any) is never of class error or unclassified.
--        No call errors or yields. In-domain calls that are a player's real action (ACTIONS) are not sent.
--        Server-to-client remotes fired by the client are refused "direction" (forge).
--        RejectedCallsPreserveAuthoritativeState: after each remote, before any yield and again after the
--        deferred work drained, every loaded player's profile (re-fetched, the same table, deep-equal),
--        trade session, invites, trade locks and pending settlement, the VIP daily's promised amount,
--        Ice's owed re-sync flag and refusal counts and every reservation a player holds are unchanged,
--        except what MAY_CHANGE lists (the TraceUpdate refusal hook, GetProfile's VIP promise) and the
--        Exhibit clock fields (CLOCK_FIELDS, only across a yield). A GetProfile call writes the VIP promise
--        only when answered for a VIP owner (spec rev 168: it replaced the removed daily card's snapshot).
--        ActiveTradeRejectsForeignOffer (2 players): inside an open trade, another player's pet, a mixed
--        offer, duplicates and an oversized offer are refused with literal reasons and nothing moves; then
--        the trade remotes' corpus runs inside that session. SettingSetRejectsInvalidValuesForKnownKeys,
--        PetActionsValidateListMembersByAction, ClaimableVipDailyRejectsExtraArgs and
--        RefusedTracePreservesMeltAndReservation: literal refusals, the layer that refuses (Guard's log
--        line or none), and the state before and after (which trace fields a taken report may advance).
--        BootBindsEveryDeclaredRemote; the two RemoteFunctions' answer shapes and per-player isolation;
--        CorpusRequiresRealForeignFixtures. KillSwitchRefusalsArePausedClass (SAFE-05 gates through Guard):
--        before any kill state is read the trade remotes refuse "starting" and a fail-open path is not
--        refused by its switch; with every mechanic switch on, each gated remote's probe is refused "paused";
--        both carry class paused (never scored), one record, one client notice, and no state changes.
--   AC3  500 calls of every remote in one second (a fake RateLimit clock): burst..burst + rate pass
--        (literal budgets), the handler sees exactly those, the drops reach the hooks aggregated; the
--        flooding player's other remote is served mid-flood; another player's valid calls in that second
--        all pass and reach the handler. With the real clock, a window's timer reports the drops left.
-- Everything runs muted (Guard.muted: no ActionRejected lines, no toasts; the sinks keep them for the
-- checks) and under PlayerData.markQA; every case restores what it set up.

local QaTarget = require(script.Parent.QaTarget) :: any
local SecurityCorpus = require(script.Parent:WaitForChild("SecurityCorpus")) :: any
local D = require(script.Parent:WaitForChild("SecurityDomains")) :: any
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Server = ServerScriptService:WaitForChild("Server")
local Systems = Server:WaitForChild("Systems")
local NetFolder = Server:WaitForChild("Net")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Logic = Shared:WaitForChild("Logic")

type Args = { [number]: any, n: number }
type Ctx = { p: Player, b: Player?, profile: any, S: any }
type Probe = (ctx: Ctx) -> (Args?, string?)
type Rec = { player: Player, remote: string, reason: string, count: number, class: string }
type Recorder = {
	refusals: { Rec },
	logs: { string },
	notices: { { player: Player, payload: { [string]: any } } },
	sinks: any,
	off: () -> (),
}

local P = D.P
local NO_BLOCK = "qa-no-such-block"
local NO_UID = "qa-no-such-uid"
local FUNCTIONS = { GetProfile = true, GetBestiary = true }

-- The cases a run with players must execute (the last case checks).
local CASES = {
	"boot",
	"fuzz",
	"settings",
	"petActions",
	"vipDaily",
	"trace",
	"functions",
	"fixtures",
	"trade",
	"flood",
	"floodOther",
	"timer",
	"killSwitch",
}

-- Profile fields the server's own clock advances while a test yields (Systems/Exhibit's 1 s step: the
-- collector's income and play time). Compared between calls that never yield; left out across a yield.
local CLOCK_FIELDS = { { "stats", "playSeconds" }, { "collector", "stored" }, { "collector", "lastAt" } }

-- Server state besides the profiles a remote's refused calls may change (literal); everything else stays.
-- Not authoritative and not compared: Guard stats, RateLimit buckets and drop windows, and the diagnostic
-- lists Trade.rejections and Pets' follow refusals.
local MAY_CHANGE: { [string]: { [string]: boolean } } = {
	-- Systems/Ice's TraceUpdate refusal hook: counts every refusal; an untaken one (rate, error, args) owes the
	-- client a re-sync on its next taken report (rev 160b)
	TraceUpdate = { owesSync = true, traceRejects = true },
	-- the VIP daily's promised amount (Systems/VipDaily, the Sync provider an answered GetProfile runs):
	-- checked per call, written only by an answered call for a VIP owner
	GetProfile = { vipPromise = true },
}

local function wire(ctx: Ctx): number
	return ctx.S.PowerLogic.toWire(ctx.S.Power.get(ctx.p))
end

-- Probes: well-formed calls the handler refuses or treats as a no-op (an id nothing has, the mode already
-- set, an empty build, no trade session, a value the key refuses). Several where the handler branches.
local PROBES: { [string]: { any } } = {
	TraceBegin = {
		function(ctx)
			return P(NO_BLOCK, 1, 0, wire(ctx))
		end,
	},
	TraceUpdate = {
		function(ctx)
			return P(NO_BLOCK, 1, 1, 0, {}, nil, wire(ctx), 0)
		end,
	},
	TraceEnd = {
		function()
			return P(NO_BLOCK) -- a no-op by design (the reservation times out)
		end,
	},
	PetAction = {
		function()
			return P("lock", NO_UID, true) -- "not owned"
		end,
		function()
			return P("release", { NO_UID }) -- "not owned" (all or nothing)
		end,
		function()
			return P("evolve", { NO_UID, `{NO_UID}-2`, `{NO_UID}-3` }) -- "not owned"
		end,
	},
	PetFollow = {
		function()
			return P(NO_UID, true)
		end,
	},
	PetRename = {
		function()
			return P(NO_UID, "Bob") -- "not owned" before the text filter (no yield)
		end,
	},
	PetLoadout = {
		function(ctx)
			local L = ctx.S.LoadoutLogic
			for i = 1, 3 do
				if #L.get(ctx.profile, "follow", i) == 0 then
					return P("apply", "follow", i) -- "build empty"
				end
			end
			if not ctx.S.Exhibit.baseIndex(ctx.p) then
				return P("apply", "base", 1) -- "stale": no base yet
			end
			for i = 1, 3 do
				if #L.get(ctx.profile, "base", i) == 0 then
					return P("apply", "base", i)
				end
			end
			return nil, "every build of the player is filled (clear one build for the run)"
		end,
	},
	ExhibitAction = {
		function()
			return P("place", NO_UID, 1)
		end,
	},
	BuyUpgrade = {
		function()
			return P("qa-no-such", 1)
		end,
	},
	ZoneAction = {
		function()
			return P("unlock", "qa-no-such-zone")
		end,
	},
	TradeInvite = {
		function(ctx)
			return P(ctx.p.UserId) -- "self"
		end,
	},
	TradeRespond = {
		function()
			return P("qa-no-invite", true)
		end,
	},
	TradeSetOffer = {
		function()
			return P({ NO_UID }) -- "no trade" (the session case is ActiveTradeRejectsForeignOffer)
		end,
	},
	PanelState = {
		function()
			return P(false)
		end,
	},
	TradeReady = {
		function()
			return P(true, 0)
		end,
	},
	TradeConfirm = {
		function()
			return P(0)
		end,
	},
	TradeCancel = {
		function()
			return P()
		end,
	},
	VoucherAction = {
		function()
			return P("use", "qa-no-such-key")
		end,
	},
	ShopAction = {
		function()
			return P("buy", "qa-no-such-key")
		end,
		function()
			return P("vipDaily") -- "vip claimed" (the case makes the VIP daily unclaimable first)
		end,
	},
	SettingSet = {
		function()
			return P("music", 1.5) -- a volume key out of 0..1: the handler's "args"
		end,
		function()
			return P("lowFx", 0.5) -- a toggle key with a number
		end,
		function()
			return P("qa-no-such-key", true)
		end,
	},
	StaffCommand = {
		function()
			return P("open", 123456, {}, "") -- read-only even for the Studio owner
		end,
	},
	TitleEquip = {
		function()
			return P("qa-no-such-title")
		end,
	},
	StyleEquip = {
		function()
			return P("beam", "qa-no-such-style")
		end,
		function()
			return P("decor", "qa-no-such-decor", true)
		end,
	},
	HuddleFollow = {
		function()
			return P("qa-no-such-huddle")
		end,
	},
	HuddleBase = {
		function()
			return P("qa-no-such-huddle")
		end,
	},
	PowerSet = {
		function(ctx)
			return P(wire(ctx)) -- the mode already set: no change
		end,
	},
	GetProfile = {
		function()
			return P()
		end,
	},
	GetBestiary = {
		function()
			return P()
		end,
	},
}

local VOLUME = { music = true, sfx = true, ui = true }
local TOGGLE = { lowFx = true, tradeRequests = true, cameraShake = true, helpers = true, pinActive = true }

-- In-domain calls that are a player's real action (they change the profile by design): not sent.
local ACTIONS: { [string]: (args: Args, probe: Args, ctx: Ctx) -> boolean } = {
	PowerSet = function(args, probe)
		return args[1] ~= probe[1]
	end,
	StaffCommand = function(args)
		return args[1] ~= "open" -- never issue a write or change a pending approval
	end,
	TitleEquip = function(args)
		return args[1] == "" -- unequip
	end,
	StyleEquip = function(args)
		return args[2] == "" -- unequip the look
	end,
	PetLoadout = function(args, probe)
		return args[3] ~= probe[3] -- another build
	end,
	SettingSet = function(args)
		local key, value = args[1], args[2]
		if VOLUME[key] then
			return type(value) == "number" and value >= 0 and value <= 1
		end
		return TOGGLE[key] == true and type(value) == "boolean"
	end,
	-- an invite to another player in the server (Studio test players are -1, -2, ...)
	TradeInvite = function(args, _probe, ctx)
		local q = if type(args[1]) == "number" then Players:GetPlayerByUserId(args[1]) else nil
		return q ~= nil and q ~= ctx.p
	end,
}

local function count(t: { [any]: any }): number
	local n = 0
	for _ in t do
		n += 1
	end
	return n
end

local function rootOf(p: Player): BasePart?
	local character = p.Character
	return if character then character:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
end

local function services(): any
	local Data = Server:WaitForChild("Data")
	return {
		PlayerData = require(Data:WaitForChild("PlayerData")) :: any,
		Guard = require(NetFolder:WaitForChild("Guard")) :: any,
		RateLimit = require(NetFolder:WaitForChild("RateLimit")) :: any,
		Contracts = require(NetFolder:WaitForChild("Contracts")) :: any,
		Power = require(Systems:WaitForChild("Power")) :: any,
		Exhibit = require(Systems:WaitForChild("Exhibit")) :: any,
		Trade = require(Systems:WaitForChild("Trade")) :: any,
		Pets = require(Systems:WaitForChild("Pets")) :: any,
		Perks = require(Systems:WaitForChild("Perks")) :: any,
		Movement = require(Systems:WaitForChild("Movement")) :: any,
		Ice = require(Systems:WaitForChild("Ice")) :: any,
		VipDaily = require(Systems:WaitForChild("VipDaily")) :: any,
		KillSwitch = require(Systems:WaitForChild("KillSwitch")) :: any,
		Album = require(Systems:WaitForChild("Album")) :: any,
		QA = require(Systems:WaitForChild("QA")) :: any,
		PowerLogic = require(Logic:WaitForChild("PowerLogic")) :: any,
		LoadoutLogic = require(Logic:WaitForChild("LoadoutLogic")) :: any,
		DailyLogic = require(Logic:WaitForChild("DailyLogic")) :: any,
		TradeLogic = require(Logic:WaitForChild("TradeLogic")) :: any,
		IceLogic = require(Logic:WaitForChild("IceLogic")) :: any,
		FocusFrame = require(Logic:WaitForChild("FocusFrame")) :: any,
		PetsConfig = require(Shared:WaitForChild("Config"):WaitForChild("Pets")) :: any,
		Biomes = require(Shared:WaitForChild("Config"):WaitForChild("Biomes")) :: any,
	}
end

-- Runs `body`, then `cleanup` whatever happened; a failure (or skip) of `body` goes on after the cleanup.
local function guarded(body: () -> (), cleanup: () -> ())
	local ok, err = pcall(body :: any)
	cleanup()
	if not ok then
		error(err, 0)
	end
end

-- State snapshots ---------------------------------------------------------------------------------------

local function heldBy(S: any, q: Player): { [string]: any }
	local out = {}
	for id, block in S.Ice.all() do
		if block.reservedBy == q or (type(block.helpers) == "table" and block.helpers[q] ~= nil) then
			out[id] = D.copy({
				reservedBy = block.reservedBy,
				face = block.face,
				entry = block.entry,
				cracked = block.cracked,
				melt = block.melt,
				seq = block.seq,
				bank = block.bank,
				reportAt = block.reportAt,
				lastProgress = block.lastProgress,
			})
		end
	end
	return out
end

-- Every loaded player's authoritative state, re-fetched (Codex review #2).
local function snapshot(S: any): { [Player]: { [string]: any } }
	local snap = {}
	for _, q in Players:GetPlayers() do
		local profile = S.PlayerData.get(q)
		local locks = {}
		if profile then
			for uid in profile.pets do
				if S.Pets.isTradeLocked(q, uid) then
					locks[uid] = true
				end
			end
		end
		local invites = S.Trade.invitesOf(q)
		table.sort(invites, function(x: any, y: any): boolean
			return x.id < y.id
		end)
		snap[q] = {
			ref = profile,
			profile = D.copy(profile),
			session = D.copy(S.Trade.sessionOf(q)),
			invites = invites,
			locks = locks,
			resolving = S.Trade.isResolving(q) or false,
			-- the amount only: every sync re-stamps `at` (Systems/Sync), refused calls or not
			vipPromise = (S.VipDaily.promiseOf(q) or {}).n or false,
			owesSync = S.Ice.owesSync(q),
			traceRejects = S.Ice.traceRejects(q),
			held = heldBy(S, q),
		}
	end
	return snap
end

local function strip(profile: any): any
	if type(profile) ~= "table" then
		return profile
	end
	local out = table.clone(profile)
	for _, path in CLOCK_FIELDS do
		local parent = out[path[1]]
		if type(parent) == "table" then
			local copy = table.clone(parent)
			copy[path[2]] = nil
			out[path[1]] = copy
		end
	end
	return out
end

-- The first difference (nil: none) except the `allowed` keys; `drained`: after a yield (CLOCK_FIELDS out).
local function compare(before: any, after: any, allowed: { [string]: boolean }?, drained: boolean?): string?
	for q, was in before do
		local now = after[q]
		if not now then
			continue -- left the server (not a remote's doing; the run then fails on its fixtures)
		end
		if now.ref ~= was.ref then
			return `{q.Name}: the profile table was replaced`
		end
		for key, value in was do
			if key == "ref" or (allowed and allowed[key]) then
				continue
			end
			local x, y = value, now[key]
			if key == "profile" and drained then
				x, y = strip(x), strip(y)
			end
			local d = D.diff(y, x, `{q.Name}.{key}`)
			if d then
				return d
			end
		end
	end
	return nil
end

-- Lets deferred work (task.defer, hooks, timers due now) run before the second comparison.
local function drain()
	for _ = 1, 3 do
		task.wait()
	end
end

-- Calls --------------------------------------------------------------------------------------------------

local function recorder(S: any): Recorder
	local rec: Recorder = { refusals = {}, logs = {}, notices = {}, sinks = nil, off = function() end }
	rec.off = S.Guard.onReject(function(player: Player, remote: string, reason: string, n: number, class: string)
		table.insert(rec.refusals, { player = player, remote = remote, reason = reason, count = n, class = class })
	end)
	rec.sinks = {
		log = function(line: string)
			table.insert(rec.logs, line)
		end,
		notify = function(player: Player, payload: { [string]: any })
			table.insert(rec.notices, { player = player, payload = payload })
		end,
	}
	return rec
end

local function since<T>(list: { T }, from: number): { T }
	local out = {}
	for k = from + 1, #list do
		table.insert(out, list[k])
	end
	return out
end

-- "" when `list` holds exactly one refusal for `q` with these fields (count 1), else what differs.
local function oneRefusal(list: { Rec }, q: Player, remote: string, reason: string, class: string): string
	local mine = {}
	for _, r in list do
		if r.player == q then
			table.insert(mine, r)
		end
	end
	if #mine ~= 1 then
		local seen = {}
		for _, r in mine do
			table.insert(seen, `{r.remote} {r.reason}/{r.class} x{r.count}`)
		end
		return `{#mine} refusals ({table.concat(seen, "; ")}), want one {remote} {reason}/{class}`
	end
	local r = mine[1]
	local got = `{r.remote} {r.reason} {r.class} {r.count}`
	local want = `{remote} {reason} {class} 1`
	return if got == want then "" else `refusal {got}, want {want}`
end

-- One call through the real pipeline: (escaped error or nil, yielded, answer).
local function send(S: any, name: string, q: Player, args: Args): (string?, boolean, any)
	local done, err, answer = false, nil :: string?, nil :: any
	task.spawn(function()
		local ok, result = pcall(function(): any
			if FUNCTIONS[name] then
				return S.Guard.invoke(name, q, table.unpack(args, 1, args.n))
			end
			S.Guard.dispatch(name, q, table.unpack(args, 1, args.n))
			return nil
		end)
		if ok then
			answer = result
		else
			err = tostring(result)
		end
		done = true
	end)
	return err, not done, answer
end

-- A fake RateLimit clock that gives every call a full bucket (the floods are AC3); returns the restore.
local function fullBuckets(S: any): () -> ()
	local now = os.clock()
	S.RateLimit.setClock(function()
		now += 1000
		return now
	end)
	return function()
		S.RateLimit.setClock(os.clock)
	end
end

-- Sends one call and checks it against the oracle; returns whether it reached the handler.
type Check = {
	S: any,
	rec: Recorder,
	fail: (string) -> (),
	stats: { sent: number, handled: number, refused: number },
}

local function checkCall(
	k: Check,
	name: string,
	q: Player,
	args: Args,
	label: string,
	inst: { [number]: boolean }?
): boolean
	local S, rec = k.S, k.rec
	local s2c = D.SERVER_TO_CLIENT[name] ~= nil
	local want, why = false, nil :: string?
	if not s2c then
		want, why = D.call(D.DOMAINS[name], args, args.n, inst)
	end
	local promised = if name == "GetProfile" then S.VipDaily.promiseOf(q) else nil
	local before = S.Guard.stats(name)
	local r0, l0, n0 = #rec.refusals, #rec.logs, #rec.notices
	local unclassified = #S.Guard.unclassified()
	local err, yielded, answer = send(S, name, q, args)
	k.stats.sent += 1
	local reached = S.Guard.stats(name).handled - before.handled
	local refusals = since(rec.refusals, r0)
	local where = `{name} {label}`
	if err then
		k.fail(`{where}: error escaped: {err}`)
	end
	if yielded then
		k.fail(`{where}: the call yielded`)
	end
	if #S.Guard.unclassified() ~= unclassified then
		local list = S.Guard.unclassified()
		k.fail(`{where}: unclassified refusal {list[#list]}`)
	end
	for _, r in refusals do
		if r.class == "error" then
			k.fail(`{where}: refused "{r.reason}" of class error`)
		end
	end
	if s2c then
		local one = oneRefusal(refusals, q, name, "direction", "forge")
		if one ~= "" or reached ~= 0 then
			k.fail(`{where}: a client's call to a server-to-client remote: {one}`)
		end
		k.stats.refused += 1
	elseif not want then
		k.stats.refused += 1
		local one = oneRefusal(refusals, q, name, "args", if name == "VoucherAction" then "forge" else "args")
		local logs = since(rec.logs, l0)
		local line = `ActionRejected {name} args {why} ({q.Name})`
		local told = #rec.notices - n0
		local acknowledges = name == "TraceBegin" or name == "HuddleFollow" or name == "HuddleBase"
		local notice = rec.notices[n0 + 1]
		if reached ~= 0 then
			k.fail(`{where}: outside the domain ({why}) but reached the handler`)
		elseif one ~= "" then
			k.fail(`{where}: {one}`)
		elseif #logs ~= 1 or logs[1] ~= line then
			k.fail(`{where}: logged "{tostring(logs[1])}" ({#logs} lines), want "{line}"`)
		elseif told ~= (if acknowledges then 1 else 0) then
			k.fail(`{where}: {told} client notices`)
		elseif
			notice
			and (
				notice.player ~= q
				or notice.payload.remote ~= name
				or notice.payload.quiet ~= true
				or notice.payload.reason ~= "args"
			)
		then
			k.fail(`{where}: wrong quiet refusal`)
		elseif FUNCTIONS[name] and answer ~= nil then
			k.fail(`{where}: refused but answered`)
		end
	else
		k.stats.handled += reached
		if reached ~= 1 then
			k.fail(`{where}: inside the domain but the handler ran {reached} times`)
		end
		if #refusals > 1 then
			k.fail(`{where}: {#refusals} refusals for one call`)
		end
		if FUNCTIONS[name] and label == "probe" and answer == nil then
			k.fail(`{where}: no answer`)
		end
	end
	if name == "GetProfile" then
		-- the VIP promise: an answered call of a VIP owner promises today's amount; any other call leaves it as
		-- it was (amount and stamp)
		local promise = S.VipDaily.promiseOf(q)
		local answered = reached == 1 and answer ~= nil
		if answered and S.Perks.ownsPass(q, "vip") then
			local amount = S.VipDaily.amount(q)
			if not promise or promise.n ~= amount then
				k.fail(`{where}: VIP promise {tostring(promise and promise.n)}, want {amount}`)
			end
		else
			local d = D.diff(promise, promised, `{where} VIP promise`)
			if d then
				k.fail(`{where}: the VIP promise changed (answered {answered}): {d}`)
			end
		end
	end
	return reached == 1
end

-- Every corpus value, boundary, omitted trailing argument and extra argument around `probe`.
local function sweep(k: Check, name: string, ctx: Ctx, probe: Args, values: { any }, actions: any?)
	local domains = D.DOMAINS[name]
	local action = actions and actions[name]
	local excluded = 0
	local function go(args: Args, label: string, inst: { [number]: boolean }?)
		if action and D.call(domains, args, args.n, inst) and action(args, probe, ctx) then
			excluded += 1
			return -- a real action
		end
		checkCall(k, name, ctx.p, args, label, inst)
	end
	for i, d in domains do
		local list = table.clone(values)
		for _, b in D.boundaries(d) do
			table.insert(list, b)
		end
		for _, v in list do
			local args = table.clone(probe) :: any
			args[i] = v.value
			args.n = math.max(probe.n, i)
			go(args, `arg{i} {v.label}`, if v.instance then { [i] = true } else nil)
		end
	end
	for n = 0, #domains - 1 do
		local cut = table.clone(probe) :: any
		cut.n = n
		go(cut, `only {n} arguments`)
	end
	for _, extra in { { "extra nil", nil }, { "extra 1", 1 }, { "extra table", {} } } :: { { any } } do
		local args = table.clone(probe) :: any
		args[#domains + 1] = extra[2]
		args.n = #domains + 1
		go(args, extra[1])
	end
	return excluded
end

return function(t: any)
	local executed: { [string]: boolean } = {}

	-- Edit mode and Open Cloud (no player) skip; a server with players must run every case (Codex review #3).
	local function setup(two: boolean): Ctx
		if not RunService:IsRunning() or #Players:GetPlayers() == 0 then
			t.skip("needs Studio Play with players; Edit mode and Open Cloud cannot run the engine cases")
		end
		local S = services()
		local root = script.Parent
		local target = if root then root:GetAttribute(QaTarget.ATTRIBUTE) else nil
		assert(
			type(target) == "number",
			'run it as ServerStorage.QA:Invoke("runTests", <QA userId>, "SecurityFuzz") (no explicit QA target)'
		)
		local p = QaTarget.player()
		assert(p, `the QA target {target} is not in the server or not on the QA allowlist`)
		local profile = S.PlayerData.get(p)
		assert(profile, "the QA player's profile is not loaded")
		assert(rootOf(p), "the QA player has no character")
		local b: Player? = nil
		assert(S.PlayerData.USE_MOCK, "SecurityFuzz requires isolated mock sessions")
		if two then
			local pair = QaTarget.participants()
			assert(
				#pair == 2 and pair[1] == p and #Players:GetPlayers() == 2,
				"name both QA participants in an isolated two-player run"
			)
			b = pair[2]
			assert(b and b ~= p and S.PlayerData.get(b) and rootOf(b), "second QA participant not ready")
			S.PlayerData.markQA(b)
		end
		S.PlayerData.markQA(p)
		return { p = p :: Player, b = b, profile = profile, S = S }
	end

	-- Makes `q`'s VIP daily unclaimable for the case (a claim is a real action); returns the restore.
	local function unclaimable(S: any, q: Player): () -> ()
		local profile = S.PlayerData.get(q)
		local vip = profile and profile.vip
		if not vip or not S.DailyLogic.canClaim(vip.lastDaily, os.time()) then
			return function() end
		end
		local saved = vip.lastDaily
		vip.lastDaily = os.time()
		return function()
			vip.lastDaily = saved
		end
	end

	-- A mock-only record avoids discovery, Ftue, album and achievement side effects.
	local function ownPet(S: any, q: Player, temporary: { [Player]: string }): string
		local profile = S.PlayerData.get(q)
		for uid, rec in profile.pets do
			if type(rec) == "table" then
				return uid
			end
		end
		local id = `qa-fixture-{q.UserId}`
		temporary[q] = id
		profile.pets[id] = {
			id = id,
			sp = S.PetsConfig.list[1].id,
			sz = 1,
			va = "normal",
			stars = 1,
			sk = 1,
			lk = false,
			bd = false,
			src = "thaw",
			at = os.time(),
		}
		return id
	end

	local function newCheck(S: any, fails: { string }): Check
		return {
			S = S,
			rec = recorder(S),
			fail = function(line: string)
				if #fails < 60 then
					table.insert(fails, line)
				end
			end,
			stats = { sent = 0, handled = 0, refused = 0 },
		}
	end

	local function names(): { string }
		local out = {}
		for name in D.BUDGETS do
			table.insert(out, name)
		end
		table.sort(out)
		return out
	end

	-- AC1/AC2: the boot ---------------------------------------------------------------------------------------

	t.test(
		"SAFE-01-AC2 engine: the boot bound every declared remote with its class (BootBindsEveryDeclaredRemote)",
		function()
			local ctx = setup(false)
			local S = ctx.S
			t.expect(table.concat(S.Guard.missing(), ",")).toBe("")
			local folder = ReplicatedStorage:FindFirstChild("Remotes")
			assert(folder, "no ReplicatedStorage.Remotes")
			local fails = {}
			local kinds = S.Guard.registered()
			for _, name in names() do
				local s2c = D.SERVER_TO_CLIENT[name]
				local class = if FUNCTIONS[name]
					then "RemoteFunction"
					elseif s2c == "unreliable" then "UnreliableRemoteEvent"
					else "RemoteEvent"
				local kind = if FUNCTIONS[name] then "function" elseif s2c then "s2c" else "event"
				local remote = folder:FindFirstChild(name)
				if not remote or remote.ClassName ~= class then
					table.insert(fails, `{name}: {remote and remote.ClassName or "missing"}, want {class}`)
				end
				if kinds[name] ~= kind then
					table.insert(fails, `{name}: registered {tostring(kinds[name])}, want {kind}`)
				end
				if not S.Contracts.REMOTES[name] then
					table.insert(fails, `{name}: no contract`)
				end
			end
			for _, remote in folder:GetChildren() do
				if D.BUDGETS[remote.Name] == nil then
					table.insert(fails, `{remote.Name}: a remote no contract declares`)
				end
			end
			t.expect(count(kinds)).toBe(count(D.BUDGETS))
			t.expect(table.concat(fails, "\n")).toBe("")
			executed.boot = true
		end
	)

	-- AC2: every remote -------------------------------------------------------------------------------------

	t.test(
		"SAFE-01-AC2 engine: every remote's corpus through its real handler; refused calls change no state",
		function()
			local ctx = setup(false)
			local S, p = ctx.S, ctx.p
			local fails = {}
			local k = newCheck(S, fails)
			local other: Player? = nil
			for _, q in Players:GetPlayers() do
				if q ~= p then
					other = q
				end
			end
			local values = SecurityCorpus.values(if other then { player = other, character = other.Character } else nil)
			S.Trade.clearForTests(p) -- no trade session: Cancel and an empty offer would be real actions
			local restoreVip = unclaimable(S, p)
			local probesSent, probesWanted = 0, 0
			guarded(function()
				for _, name in names() do
					task.wait() -- between remotes only: a remote's calls and its first comparison never yield
					local probes: { any }? = if D.SERVER_TO_CLIENT[name]
						then {
							function(): (Args?, string?)
								return P(), nil
							end,
						}
						else PROBES[name]
					if not probes then
						k.fail(`{name}: no probe in SecurityFuzz.spec (a new remote needs one)`)
						continue
					end
					probesWanted += #probes
					local before = snapshot(S)
					local restoreClock = fullBuckets(S)
					local ok, err = S.Guard.muted(function()
						for i, probeFn in probes do
							local probe, why = probeFn(ctx)
							if not probe then
								k.fail(`{name} probe {i}: not sent ({why})`)
								continue
							end
							probesSent += 1
							if not D.SERVER_TO_CLIENT[name] and not D.call(D.DOMAINS[name], probe, probe.n) then
								k.fail(`{name} probe {i}: outside its own domain (a test bug)`)
							end
							checkCall(k, name, p, probe, "probe")
							if D.SERVER_TO_CLIENT[name] then
								for _, v in values do
									checkCall(k, name, p, P(v.value), v.label)
								end
							else
								sweep(k, name, ctx, probe, values, ACTIONS)
							end
						end
					end, k.rec.sinks)
					restoreClock()
					S.RateLimit.clear(p)
					if not ok then
						k.fail(`{name}: the test's own code failed: {err}`)
					end
					local d = compare(before, snapshot(S), MAY_CHANGE[name])
					if d then
						k.fail(`{name}: state changed ({d})`)
					end
					drain()
					d = compare(before, snapshot(S), MAY_CHANGE[name], true)
					if d then
						k.fail(`{name}: state changed by deferred work ({d})`)
					end
				end
			end, function()
				k.rec.off()
				restoreVip()
				S.RateLimit.setClock(os.clock)
				S.RateLimit.clear(p)
			end)
			-- GetProfile still answers
			local answer = S.Guard.invoke("GetProfile", p)
			t.expect(type(answer) == "table" and type(answer.state) == "table").toBe(true)
			S.RateLimit.clear(p)
			print(
				`[SecurityFuzz] {k.stats.sent} calls, {k.stats.refused} refused before a handler, {k.stats.handled} into handlers, {probesSent}/{probesWanted} probes`
			)
			-- not vacuous: every probe sent, thousands of calls, hundreds into the real handlers
			t.expect(probesSent).toBe(probesWanted)
			-- 34 probes of the 28 client-to-server remotes and 9 sinks
			t.expect(probesWanted).toBe(43)
			t.expect(k.stats.sent > 2500).toBe(true)
			t.expect(k.stats.handled > 300).toBe(true)
			t.expect(table.concat(fails, "\n")).toBe("")
			executed.fuzz = true
		end
	)

	-- One literal case: (args, reason, class, Guard's sub-reason or nil for a handler refusal).
	type Literal = { args: Args, reason: string, class: string, guard: string? }

	-- Sends literal cases of `name` for `q` and checks the record, the refusing layer and the client notice.
	local function literalCases(k: Check, name: string, q: Player, cases: { Literal })
		for i, case in cases do
			local r0, l0 = #k.rec.refusals, #k.rec.logs
			local before = k.S.Guard.stats(name)
			local err, yielded = send(k.S, name, q, case.args)
			local where = `{name} case {i}`
			local reached = k.S.Guard.stats(name).handled - before.handled
			local one = oneRefusal(since(k.rec.refusals, r0), q, name, case.reason, case.class)
			local logs = since(k.rec.logs, l0)
			local wantLines = if case.guard then { `ActionRejected {name} args {case.guard} ({q.Name})` } else {}
			if err or yielded then
				k.fail(`{where}: {err or "yielded"}`)
			elseif one ~= "" then
				k.fail(`{where}: {one}`)
			elseif reached ~= (if case.guard then 0 else 1) then
				k.fail(
					`{where}: the handler ran {reached} times (want the {if case.guard then "Guard" else "handler"})`
				)
			elseif table.concat(logs, "|") ~= table.concat(wantLines, "|") and case.guard then
				k.fail(`{where}: logged "{table.concat(logs, "|")}", want "{wantLines[1]}"`)
			end
		end
	end

	t.test(
		"SAFE-01-AC2 engine: SettingSet refuses invalid values for known keys (SettingSetRejectsInvalidValuesForKnownKeys)",
		function()
			local ctx = setup(false)
			local S, p = ctx.S, ctx.p
			local fails = {}
			local k = newCheck(S, fails)
			local cases: { Literal } = {}
			local function add(args: Args, guard: string?)
				table.insert(cases, { args = args, reason = "args", class = "args", guard = guard })
			end
			for key in VOLUME do
				add(P(key, 1.01)) -- the handler: a volume is 0..1
				add(P(key, -0.01))
				add(P(key, true))
				add(P(key, 0 / 0), "arg2:check") -- the contract: a boolean or a finite number
				add(P(key, math.huge), "arg2:check")
				add(P(key, "0.5"), "arg2:check")
			end
			for key in TOGGLE do
				add(P(key, 0.5)) -- the handler: a toggle is a boolean
				add(P(key, 1))
				add(P(key, "true"), "arg2:check")
			end
			add(P("qa-no-such-key", true))
			add(P(string.rep("m", 25), true), "arg1:length")
			add(P("music\u{200B}", 0.5), "arg1:control")
			local before = snapshot(S)
			local restoreClock = fullBuckets(S)
			guarded(function()
				local ok, err = S.Guard.muted(function()
					literalCases(k, "SettingSet", p, cases)
				end, k.rec.sinks)
				if not ok then
					k.fail(`the test's own code failed: {err}`)
				end
			end, function()
				restoreClock()
				k.rec.off()
				S.RateLimit.clear(p)
			end)
			t.expect(compare(before, snapshot(S))).toBe(nil)
			drain()
			t.expect(compare(before, snapshot(S), nil, true)).toBe(nil)
			t.expect(#cases).toBe(36) -- 3 volume keys x 6, 5 toggles x 3, 3 more
			t.expect(table.concat(fails, "\n")).toBe("")
			executed.settings = true
		end
	)

	t.test(
		"SAFE-01-AC2 engine: PetAction validates list members per action (PetActionsValidateListMembersByAction)",
		function()
			local ctx = setup(false)
			local S, p = ctx.S, ctx.p
			local fails = {}
			local k = newCheck(S, fails)
			local temporary: { [Player]: string } = {}
			local own = ownPet(S, p, temporary)
			local many = {}
			for i = 1, 101 do
				many[i] = `{NO_UID}-{i}`
			end
			local tooLong = {}
			for i = 1, 129 do
				tooLong[i] = `{NO_UID}-{i}`
			end
			local holey: { [number]: string } = { own }
			holey[3] = NO_UID
			local keyed: { [any]: any } = { own }
			keyed.x = NO_UID
			local function guardArgs(args: Args, sub: string): Literal
				return { args = args, reason = "args", class = "args", guard = sub }
			end
			local function handler(args: Args, reason: string, class: string): Literal
				return { args = args, reason = reason, class = class }
			end
			local cases: { Literal } = {}
			for _, action in { "release", "evolve" } do
				-- malformed members: the contract (Contracts.uidOrUids) refuses the whole call
				table.insert(cases, guardArgs(P(action, { own, 5, NO_UID } :: { any }), "arg2:check"))
				table.insert(cases, guardArgs(P(action, { own, "a\u{200B}b", NO_UID }), "arg2:check"))
				table.insert(cases, guardArgs(P(action, { own, "a\u{85}b", NO_UID }), "arg2:check"))
				table.insert(cases, guardArgs(P(action, { own, "", NO_UID }), "arg2:check"))
				table.insert(cases, guardArgs(P(action, holey), "arg2:check"))
				table.insert(cases, guardArgs(P(action, keyed), "arg2:check"))
				table.insert(cases, guardArgs(P(action, {}), "arg2:check"))
				table.insert(cases, guardArgs(P(action, tooLong), "arg2:check"))
				table.insert(cases, guardArgs(P(action, { own, NO_UID, `{NO_UID}-2` }, "yes"), "arg3:type"))
				-- well-formed lists the action's own parser refuses (all or nothing: the owned pet stays)
				table.insert(cases, handler(P(action, { own, own, own }), "duplicate", "forge"))
				table.insert(cases, handler(P(action, { own, NO_UID, `{NO_UID}-2` }), "not owned", "forge"))
				table.insert(cases, handler(P(action, own), "args", "args")) -- a list action given one uid
				table.insert(cases, handler(P(action, { own, NO_UID, `{NO_UID}-2` }, true), "args", "args"))
			end
			table.insert(cases, handler(P("release", many), "too many", "forge")) -- 101 > PetLogic.MAX_RELEASE
			table.insert(cases, handler(P("evolve", { own, NO_UID }), "args", "args")) -- evolve takes exactly 3
			-- lock takes one uid: a list, a banned code point, a foreign uid, a non-boolean
			table.insert(cases, handler(P("lock", { own }, true), "args", "args"))
			table.insert(cases, guardArgs(P("lock", "a\u{202E}b", true), "arg2:check"))
			table.insert(cases, handler(P("lock", NO_UID, true), "not owned", "forge"))
			table.insert(cases, guardArgs(P("lock", own, "yes"), "arg3:type"))
			guarded(function()
				local before = snapshot(S)
				local restoreClock = fullBuckets(S)
				local ok, err = S.Guard.muted(function()
					literalCases(k, "PetAction", p, cases)
				end, k.rec.sinks)
				restoreClock()
				if not ok then
					k.fail(`the test's own code failed: {err}`)
				end
				t.expect(compare(before, snapshot(S))).toBe(nil)
				drain()
				t.expect(compare(before, snapshot(S), nil, true)).toBe(nil)
				t.expect(type(S.PlayerData.get(p).pets[own])).toBe("table")
			end, function()
				if temporary[p] then
					ctx.profile.pets[own] = nil
				end
				S.RateLimit.setClock(os.clock)
				k.rec.off()
				S.RateLimit.clear(p)
			end)
			t.expect(#cases).toBe(32)
			t.expect(table.concat(fails, "\n")).toBe("")
			executed.petActions = true
		end
	)

	t.test(
		"SAFE-01-AC2 engine: a claimable VIP daily refuses extra arguments (ClaimableVipDailyRejectsExtraArgs)",
		function()
			-- spec rev 168 removed the free daily reward and DailyClaim; the VIP daily (ShopAction "vipDaily") is
			-- the claim that remains, and GetProfile is the call that writes its promise
			local ctx = setup(false)
			local S, p, profile = ctx.S, ctx.p, ctx.profile
			local fails = {}
			local k = newCheck(S, fails)
			local saved = profile.vip.lastDaily
			local savedPass = S.Perks.passOverrideForQA(p, "vip")
			guarded(function()
				-- a VIP owner (the Studio QA pass) whose reward is claimable: a well-formed claim would pay
				S.Perks.setPassForQA(p, "vip", true)
				profile.vip.lastDaily = 1 -- a day long past
				task.wait(0.5) -- the pass change's re-sync (Systems/Sync, 0.15 s) promises today's amount
				drain()
				t.expect(S.VipDaily.claimable(p)).toBe(true)
				t.expect((S.VipDaily.confirmOwned(p))).toBe(true)
				t.expect(S.VipDaily.promiseOf(p) ~= nil).toBe(true)
				local coins = profile.coins
				local before = snapshot(S)
				local restoreClock = fullBuckets(S)
				local ok, err = S.Guard.muted(function()
					literalCases(k, "ShopAction", p, {
						-- the contract: two arguments at most, the key a string
						{ args = P("vipDaily", nil, 1), reason = "args", class = "args", guard = "arg3:extra" },
						{ args = P("vipDaily", nil, true), reason = "args", class = "args", guard = "arg3:extra" },
						{ args = P("vipDaily", nil, {}), reason = "args", class = "args", guard = "arg3:extra" },
						{ args = P("vipDaily", 7), reason = "args", class = "args", guard = "arg2:type" },
						{ args = P("vipDaily", { day = 7 }), reason = "args", class = "args", guard = "arg2:type" },
						-- the handler: the claim takes no key
						{ args = P("vipDaily", "coinsS"), reason = "args", class = "args" },
					})
					-- GetProfile with arguments is refused too: it answers nil and promises nothing new
					local promised = S.VipDaily.promiseOf(p)
					for _, args in { P(1), P(nil, true) } do
						local _, _, answer = send(S, "GetProfile", p, args)
						local d = D.diff(S.VipDaily.promiseOf(p), promised, "VIP promise")
						if answer ~= nil or d then
							k.fail(`GetProfile with {args.n} arguments: answered {tostring(answer)} {d or ""}`)
						end
					end
				end, k.rec.sinks)
				restoreClock()
				if not ok then
					k.fail(`the test's own code failed: {err}`)
				end
				t.expect(compare(before, snapshot(S))).toBe(nil)
				drain()
				t.expect(compare(before, snapshot(S), nil, true)).toBe(nil)
				t.expect(profile.vip.lastDaily).toBe(1) -- not claimed
				t.expect(profile.coins).toBe(coins) -- nothing paid
			end, function()
				profile.vip.lastDaily = saved
				S.Perks.setPassForQA(p, "vip", savedPass)
				k.rec.off()
				S.RateLimit.setClock(os.clock)
				S.RateLimit.clear(p)
			end)
			t.expect(table.concat(fails, "\n")).toBe("")
			executed.vipDaily = true
		end
	)

	t.test(
		"SAFE-01-AC2 engine: refused trace reports keep the melt and the reservation (RefusedTracePreservesMeltAndReservation)",
		function()
			local ctx = setup(false)
			local S, p, profile = ctx.S, ctx.p, ctx.profile
			local fails = {}
			local k = newCheck(S, fails)
			local savedHeater = profile.heater
			local block: any = nil
			guarded(function()
				S.Trade.clearForTests(p) -- a trade would refuse the reservation
				S.Ice.releaseFor(p)
				S.Movement.reset(p)
				profile.heater = 12 -- every block of the starter zone is thawable (R18)
				local starter = S.Biomes.starter.id
				local roll = S.IceLogic.rollClass(starter, "small", Random.new(166), 0)
				local hrp = rootOf(p) :: BasePart
				block =
					S.Ice.spawnBlock(starter, "qa", roll, hrp.CFrame * CFrame.new(0, -3, -7), "qa-safe01-trace", nil)
				assert(block, "no QA block")
				local face = S.FocusFrame.pickFace(block.part.CFrame, block.part.Size, hrp.Position)
				local okBegin, whyBegin = S.Ice.handlers.begin(p, block.id, face, 1, wire(ctx))
				assert(okBegin, `the reservation was refused: {whyBegin}`)
				-- fixed while the reservation lasts: who holds it, its face and entry, the melt, cracked; a report
				-- the server takes may advance seq, bank, reportAt and lastProgress (and clears owesSync)
				local function fixed(): any
					return D.copy({
						reservedBy = block.reservedBy,
						face = block.face,
						entry = block.entry,
						cracked = block.cracked,
						melt = block.melt,
					})
				end
				local function all(): any
					local s = fixed()
					s.seq, s.bank, s.reportAt, s.lastProgress =
						block.seq, block.bank, block.reportAt, block.lastProgress
					return s
				end
				local seq0, layer, layers = block.seq, block.melt.layer, #block.melt.layers
				local start = all()
				local args0 = (S.Ice.traceRejects(p).args or 0) :: number
				local base = P(block.id, seq0 + 1, layer, 0, {}, nil, wire(ctx), 0)
				local refusedHere = 0
				local restoreClock = fullBuckets(S)
				local ok, err = S.Guard.muted(function()
					-- 1. outside the domain: Guard refuses before the handler
					local values = SecurityCorpus.values()
					for i, d in D.DOMAINS.TraceUpdate do
						local list = table.clone(values)
						for _, b in D.boundaries(d) do
							table.insert(list, b)
						end
						for _, v in list do
							local args = table.clone(base) :: any
							args[i] = v.value
							local inst = if v.instance then { [i] = true } else nil
							if D.call(D.DOMAINS.TraceUpdate, args, args.n, inst) then
								continue -- in the domain: the general fuzz sends those (here one would be taken)
							end
							checkCall(k, "TraceUpdate", p, args, `arg{i} {v.label}`, inst)
							refusedHere += 1
						end
					end
					-- 2. inside the domain, refused by the handler before it takes the report (literal "args")
					literalCases(k, "TraceUpdate", p, {
						{ args = P(block.id, seq0, layer, 0, {}, nil, wire(ctx), 0), reason = "args", class = "args" },
						{
							args = P(block.id, seq0 + 1, layers + 1, 0, {}, nil, wire(ctx), 0),
							reason = "args",
							class = "args",
						},
					})
					refusedHere += 2
					local d = D.diff(all(), start, "block")
					if d then
						k.fail(`a refused report moved the block ({d})`)
					end
					if not S.Ice.owesSync(p) then
						k.fail("an untaken refusal did not owe the client a re-sync")
					end
					local counted = (S.Ice.traceRejects(p).args or 0) - args0
					if counted ~= refusedHere then
						k.fail(`traceRejects.args +{counted}, want +{refusedHere}`)
					end
					-- 3. TraceBegin refused for its arguments echoes the focus (Codex review #10)
					local n0 = #k.rec.notices
					send(S, "TraceBegin", p, P(block.id, 5, 2, wire(ctx)))
					local new = since(k.rec.notices, n0)
					local payload = new[1] and new[1].payload
					local want = { remote = "TraceBegin", reason = "args", quiet = true, blockId = block.id, entry = 2 }
					local pd = D.diff(payload, want, "payload")
					if #new ~= 1 or pd then
						k.fail(`TraceBegin face 5: {#new} notices ({pd})`)
					end
					d = D.diff(all(), start, "block")
					if d then
						k.fail(`a refused TraceBegin moved the block ({d})`)
					end
					-- 4. a report the server takes, with no samples: seq advances, the owed re-sync is paid, the
					-- melt and the reservation stay
					local _, yielded = send(S, "TraceUpdate", p, base)
					if yielded then
						k.fail("the taken report yielded")
					end
					if block.seq ~= seq0 + 1 or S.Ice.owesSync(p) then
						k.fail(`taken report: seq {block.seq} (want {seq0 + 1}), owesSync {S.Ice.owesSync(p)}`)
					end
					local startFixed = D.copy(start)
					startFixed.seq, startFixed.bank, startFixed.reportAt, startFixed.lastProgress = nil, nil, nil, nil
					d = D.diff(fixed(), startFixed, "block")
					if d then
						k.fail(`a taken report with no samples moved the melt or the reservation ({d})`)
					end
				end, k.rec.sinks)
				restoreClock()
				if not ok then
					k.fail(`the test's own code failed: {err}`)
				end
				drain()
				local startFixed = D.copy(start)
				startFixed.seq, startFixed.bank, startFixed.reportAt, startFixed.lastProgress = nil, nil, nil, nil
				t.expect(D.diff(fixed(), startFixed, "block after the drain")).toBe(nil)
				t.expect(refusedHere).toBe(354) -- 352 outside the domain and 2 literal, at SAFE-01
			end, function()
				k.rec.off()
				S.RateLimit.setClock(os.clock)
				S.RateLimit.clear(p)
				S.Ice.releaseFor(p)
				if block and S.Ice.get(block.id) == block then
					S.Ice.remove(block)
				end
				profile.heater = savedHeater
			end)
			t.expect(table.concat(fails, "\n")).toBe("")
			executed.trace = true
		end
	)

	t.test("SAFE-01-AC2 engine (2 players): the RemoteFunctions answer each player their own data", function()
		local ctx = setup(true)
		local S = ctx.S
		local fails = {}
		local pets: { [Player]: any } = {}
		for _, q in { ctx.p, ctx.b :: Player } do
			S.RateLimit.clear(q)
			local profile = S.Guard.invoke("GetProfile", q)
			-- Build the expected wire shape independently. Returning the server
			-- table itself now leaks provenance and private case references.
			local saved = S.PlayerData.get(q)
			local expected: any = {}
			for uid, pet in saved.pets do
				local record: any = table.clone(pet)
				record.pv = nil
				record.fz = if pet.fz then true else nil
				expected[uid] = record
			end
			if type(profile) ~= "table" or type(profile.state) ~= "table" or profile.pets == saved.pets then
				table.insert(fails, `GetProfile {q.Name}: invalid state or unfiltered pets`)
			else
				local diff = D.diff(profile.pets, expected, `GetProfile {q.Name} pets`)
					or D.diff(profile.state.coins, saved.coins, `GetProfile {q.Name} coins`)
					or D.diff(profile.state.followers, saved.followers, `GetProfile {q.Name} followers`)
				if diff then
					table.insert(fails, diff)
				end
			end
			pets[q] = profile and profile.pets
			local bestiary = S.Guard.invoke("GetBestiary", q)
			local d = D.diff(bestiary, S.Album.view(q), `GetBestiary {q.Name}`)
			if type(bestiary) ~= "table" or d then
				table.insert(fails, `GetBestiary {q.Name}: {d or "no table"}`)
			end
			-- a refused call answers nil; the next honest one is answered again
			for _, name in { "GetProfile", "GetBestiary" } do
				S.RateLimit.clear(q)
				local muted, refusedAnswer = nil :: any, nil :: any
				S.Guard.muted(function()
					muted = true
					refusedAnswer = S.Guard.invoke(name, q, 1)
				end)
				if not muted or refusedAnswer ~= nil or S.Guard.invoke(name, q) == nil then
					table.insert(fails, `{name} {q.Name}: a refused call answered, or the next was not`)
				end
			end
			S.RateLimit.clear(q)
		end
		t.expect(pets[ctx.p] ~= pets[ctx.b :: Player]).toBe(true)
		t.expect(table.concat(fails, "\n")).toBe("")
		executed.functions = true
	end)

	t.test("SAFE-01-AC2 engine (2 players): the corpus carries the other player's real Player and character", function()
		local ctx = setup(true)
		local b = ctx.b :: Player
		local values = SecurityCorpus.values({ player = b, character = b.Character })
		local stand, player, character = {}, false, false
		for _, v in values do
			if v.standIn then
				table.insert(stand, v.label)
			end
			player = player or (v.label == "another Player" and v.value == b)
			character = character or (v.label == "another character" and v.value == b.Character)
		end
		t.expect(table.concat(stand, ", ")).toBe("") -- CorpusRequiresRealForeignFixtures
		t.expect(player).toBe(true)
		t.expect(character).toBe(true)
		executed.fixtures = true
	end)

	t.test(
		"SAFE-01-AC2 engine (2 players): an active trade refuses a foreign offer; its remotes' corpus moves nothing",
		function()
			local ctx = setup(true)
			local S, a = ctx.S, ctx.p
			local b = ctx.b :: Player
			local fails = {}
			local k = newCheck(S, fails)
			local savedA, savedB =
				(ctx.profile.settings :: any).tradeRequests, S.PlayerData.get(b).settings.tradeRequests
			local temporary: { [Player]: string } = {}
			local policies = { [a] = table.clone(S.Perks.policy(a)), [b] = table.clone(S.Perks.policy(b)) }
			local cfB = (b.Character :: Model):GetPivot()
			guarded(function()
				for _, q in { a, b } do
					S.Ice.releaseFor(q)
					S.PlayerData.get(q).settings.tradeRequests = true
					S.Trade.clearForTests(q)
					S.RateLimit.clear(q)
					S.Perks.setPolicyForQA(q, false, true)
				end
				local aUid, bUid = ownPet(S, a, temporary), ownPet(S, b, temporary)
				-- B 6 studs from A; A invites, B accepts (honest calls through the real pipelines)
				local ra = (a.Character :: Model):GetPivot();
				(b.Character :: Model):PivotTo(ra * CFrame.new(6, 0, 0))
				S.Movement.reset(a)
				S.Movement.reset(b)
				S.Guard.dispatch("TradeInvite", a, b.UserId)
				local inv = S.Trade.invitesOf(b)[1]
				assert(inv, `no invite: {S.Trade.rejections(a)[#S.Trade.rejections(a)]}`)
				S.Guard.dispatch("TradeRespond", b, inv.id, true)
				local session = S.Trade.sessionOf(a)
				assert(session and S.Trade.sessionOf(b) == session, "no trade session")
				local others = {}
				for i = 1, 6 do
					others[i] = `{NO_UID}-{i}`
				end
				table.insert(others, 1, aUid)
				local before = snapshot(S)
				local restoreClock = fullBuckets(S)
				local ok, err = S.Guard.muted(function()
					-- ActiveTradeRejectsForeignOffer (literal reasons; Trade.setOffer parses inside the session)
					literalCases(k, "TradeSetOffer", a, {
						{ args = P({}, { vip = { n = 1 } }), reason = "args", class = "args", guard = "arg2:check" },
						{ args = P({}, { vip = 1 }, "earned"), reason = "args", class = "args", guard = "arg3:extra" },
						{ args = P({}, { incomeRush10 = 1 }), reason = "bound", class = "forge" },
						{ args = P({ bUid }), reason = "not owned", class = "forge" },
						{ args = P({ bUid, aUid }), reason = "not owned", class = "forge" },
						{ args = P({ aUid, aUid }), reason = "duplicate", class = "forge" },
						{ args = P(others), reason = "offer full", class = "forge" },
						{ args = P({ aUid, "a\u{200B}b" }), reason = "args", class = "args", guard = "arg1:check" },
						{ args = P({ aUid, 5 } :: { any }), reason = "args", class = "args", guard = "arg1:check" },
						{ args = P(aUid), reason = "args", class = "args", guard = "arg1:check" },
					})
					literalCases(k, "TradeReady", a, {
						{ args = P(true, session.offer + 1), reason = "changed", class = "stale" },
					})
					literalCases(k, "TradeConfirm", a, {
						{ args = P(session.offer + 1), reason = "changed", class = "stale" },
						{ args = P(session.offer), reason = "not ready", class = "stale" },
					})
				end, k.rec.sinks)
				if not ok then
					k.fail(`the test's own code failed: {err}`)
				end
				local d = compare(before, snapshot(S))
				if d then
					k.fail(`the literal cases changed state ({d})`)
				end
				if S.Pets.isTradeLocked(b, bUid) or S.Pets.isTradeLocked(a, aUid) then
					k.fail("a refused offer locked a pet")
				end
				-- the trade remotes' corpus inside the session (real actions not sent: an empty offer, Ready on the
				-- offer shown, Cancel)
				local values = SecurityCorpus.values({ player = b, character = b.Character })
				local inSession: { [string]: (Args, Args, Ctx) -> boolean } = {
					TradeSetOffer = function(args)
						return type(args[1]) == "table" and next(args[1]) == nil
					end,
					TradeReady = function(args)
						return args[1] == true and args[2] == session.offer
					end,
					TradeCancel = function()
						return true
					end,
				}
				local probes: { [string]: Args } = {
					TradeSetOffer = P({ bUid }),
					TradeReady = P(true, session.offer + 1),
					TradeConfirm = P(session.offer + 1),
					TradeCancel = P(1), -- only the extra-argument calls (Cancel itself is an action)
				}
				local checked = 0
				for _, name in { "TradeSetOffer", "TradeReady", "TradeConfirm", "TradeCancel" } do
					local okSweep, errSweep = S.Guard.muted(function()
						-- Account for each field, omitted argument and extra, including the three
						-- extras on zero-argument Cancel. Only real actions may be omitted.
						local domains = D.DOMAINS[name]
						local expected = #domains * (#values + 1) + 3
						for _, domain in domains do
							expected += #D.boundaries(domain)
						end
						local start = k.stats.sent
						local excluded = sweep(k, name, ctx, probes[name], values, inSession)
						local sent = k.stats.sent - start
						if sent + excluded ~= expected or sent < #domains * (#values - 2) + 3 then
							k.fail(`{name}: {sent} sent + {excluded} actions excluded of {expected} cases`)
						end
					end, k.rec.sinks)
					if okSweep then
						checked += 1
					else
						k.fail(`{name}: the test's own code failed: {errSweep}`)
					end
					d = compare(before, snapshot(S))
					if d then
						k.fail(`{name} in a session: state changed ({d})`)
					end
				end
				t.expect(checked).toBe(4)
				restoreClock()
				t.expect(S.Trade.sessionOf(a)).toBe(session) -- still open
				drain()
				d = compare(before, snapshot(S), nil, true)
				if d then
					k.fail(`state changed by deferred work ({d})`)
				end
			end, function()
				k.rec.off()
				S.RateLimit.setClock(os.clock)
				for _, q in { a, b } do
					S.Trade.clearForTests(q)
					S.RateLimit.clear(q)
					if temporary[q] then
						S.PlayerData.get(q).pets[temporary[q]] = nil
					end
					S.Perks.setPolicyForQA(q, policies[q].restrictedRandom, policies[q].paidTrading)
				end
				ctx.profile.settings.tradeRequests = savedA
				S.PlayerData.get(b).settings.tradeRequests = savedB;
				(b.Character :: Model):PivotTo(cfB)
				S.Movement.reset(b)
			end)
			t.expect(table.concat(fails, "\n")).toBe("")
			executed.trade = true
		end
	)

	-- AC3 ---------------------------------------------------------------------------------------------------

	-- 500 calls of every remote by A in one second (fake clock); A's other remote mid-flood; with `b`, B's
	-- valid calls of the same remote in that second.
	local function flood(ctx: Ctx, b: Player?): { string }
		local S, a = ctx.S, ctx.p
		local fails: { string } = {}
		local rec = recorder(S)
		local ctxB: Ctx? = if b then { p = b, b = nil, profile = S.PlayerData.get(b), S = S } else nil
		local restores = { unclaimable(S, a) }
		S.Trade.clearForTests(a) -- no trade session (Cancel would be a real action)
		if b then
			table.insert(restores, unclaimable(S, b))
			S.Trade.clearForTests(b)
		end
		guarded(function()
			for _, name in names() do
				task.wait()
				local rate, burst = D.BUDGETS[name][1], D.BUDGETS[name][2]
				local s2c = D.SERVER_TO_CLIENT[name] ~= nil
				local probeA: Args?, whyA = nil :: Args?, nil :: string?
				if s2c then
					probeA = P()
				else
					probeA, whyA = PROBES[name][1](ctx)
				end
				local probeB: Args?, whyB = nil :: Args?, nil :: string?
				if ctxB then
					if s2c then
						probeB = P()
					else
						probeB, whyB = PROBES[name][1](ctxB)
					end
				end
				if not probeA or (ctxB and not probeB) then
					table.insert(fails, `{name}: no probe ({whyA or whyB})`)
					continue
				end
				local otherName = if name == "TitleEquip" then "StyleEquip" else "TitleEquip"
				local otherArgs = (PROBES[otherName][1](ctx)) :: Args
				local before = snapshot(S)
				local t0 = os.clock()
				local now = t0
				S.RateLimit.clear(a)
				if b then
					S.RateLimit.clear(b)
				end
				S.RateLimit.setClock(function()
					return now
				end)
				local st0 = S.Guard.stats(name)
				local mid = st0
				local r0 = #rec.refusals
				local errors = 0
				local okMuted, errMuted = S.Guard.muted(function()
					for i = 0, 499 do
						now = t0 + i / 500 -- 500 calls over 0.998 s
						local err, yielded = send(S, name, a, probeA :: Args)
						if err or yielded then
							errors += 1
						end
						if i == 250 then
							local o0 = S.Guard.stats(otherName).handled
							local ro = #rec.refusals
							send(S, otherName, a, otherArgs)
							local rate0 = false
							for _, r in since(rec.refusals, ro) do
								rate0 = rate0 or (r.remote == otherName and r.reason == "rate")
							end
							if S.Guard.stats(otherName).handled ~= o0 + 1 or rate0 then
								table.insert(fails, `{name}: A's {otherName} was not served during the flood`)
							end
						end
					end
					mid = S.Guard.stats(name)
					if b and probeB then
						now = t0 + 0.999
						for _ = 1, burst do
							send(S, name, b, probeB)
						end
					end
					S.Guard.flushDrops(a)
					if b then
						S.Guard.flushDrops(b)
					end
				end, rec.sinks)
				S.RateLimit.setClock(os.clock)
				S.RateLimit.clear(a)
				if b then
					S.RateLimit.clear(b)
				end
				if not okMuted then
					table.insert(fails, `{name}: the test's own code failed: {errMuted}`)
				end
				local after = S.Guard.stats(name)
				local passed, reached = mid.passed - st0.passed, mid.handled - st0.handled
				local passedB, reachedB = after.passed - mid.passed, after.handled - mid.handled
				local dropped, reports, bDrops, classErrors = 0, 0, 0, 0
				for _, r in since(rec.refusals, r0) do
					if r.class == "error" then
						classErrors += 1
					end
					if r.remote == name and r.reason == "rate" then
						if r.player == a then
							dropped += r.count
							reports += 1
							if r.class ~= "rate" then
								table.insert(fails, `{name}: a rate drop of class {r.class}`)
							end
						elseif r.player == b then
							bDrops += r.count
						end
					end
				end
				if errors > 0 or classErrors > 0 then
					table.insert(
						fails,
						`{name}: {errors} calls errored or yielded, {classErrors} refusals of class error`
					)
				end
				if passed < burst or passed > burst + rate then
					table.insert(fails, `{name}: {passed} passed (literal burst {burst}, rate {rate})`)
				end
				if not s2c and reached ~= passed then
					table.insert(fails, `{name}: the handler saw {reached} of {passed} passed calls`)
				end
				if dropped ~= 500 - passed or reports < 1 or reports > 2 then
					table.insert(fails, `{name}: {dropped} drops in {reports} reports, want {500 - passed} in 1-2`)
				end
				if b and (passedB ~= burst or bDrops ~= 0 or (not s2c and reachedB ~= burst)) then
					table.insert(fails, `{name}: B passed {passedB} of {burst}, {reachedB} handled, {bDrops} dropped`)
				end
				local d = compare(before, snapshot(S), MAY_CHANGE[name])
				if d then
					table.insert(fails, `{name}: the flood changed state ({d})`)
				end
			end
		end, function()
			rec.off()
			for _, restore in restores do
				restore()
			end
			S.RateLimit.setClock(os.clock)
			S.RateLimit.clear(a)
			if b then
				S.RateLimit.clear(b)
			end
		end)
		return fails
	end

	t.test(
		"SAFE-01-AC3 engine: 500 calls of every remote in one second; literal budgets; the other remote served",
		function()
			local ctx = setup(false)
			t.expect(table.concat(flood(ctx, nil), "\n")).toBe("")
			executed.flood = true
		end
	)

	t.test("SAFE-01-AC3 engine (2 players): another player's valid calls in the flooded second all pass", function()
		local ctx = setup(true)
		t.expect(table.concat(flood(ctx, ctx.b), "\n")).toBe("")
		executed.floodOther = true
	end)

	t.test("SAFE-01-AC3 engine: a drop window's timer reports the drops left (real clock)", function()
		local ctx = setup(false)
		local S, p = ctx.S, ctx.p
		local rec = recorder(S)
		local function reports(): { number }
			local out = {}
			for _, r in rec.refusals do
				if r.player == p and r.remote == "TitleEquip" and r.reason == "rate" then
					t.expect(r.class).toBe("rate")
					table.insert(out, r.count)
				end
			end
			return out
		end
		local passed = 0
		guarded(function()
			S.RateLimit.setClock(os.clock)
			S.RateLimit.clear(p)
			local st0 = S.Guard.stats("TitleEquip").passed
			local t0 = os.clock()
			S.Guard.muted(function()
				for _ = 1, 500 do
					send(S, "TitleEquip", p, P("qa-no-such-title"))
				end
			end, rec.sinks)
			local elapsed = os.clock() - t0
			passed = S.Guard.stats("TitleEquip").passed - st0
			t.expect(elapsed < 0.9).toBe(true) -- one window
			-- literal budget 2 a second, burst 4
			t.expect(passed >= 4 and passed <= 4 + math.ceil(2 * elapsed)).toBe(true)
			t.expect(table.concat(reports(), ",")).toBe("1") -- the first drop at once
			task.wait(1.5) -- the window's timer (1 s) reports the rest
			t.expect(table.concat(reports(), ",")).toBe(`1,{499 - passed}`)
		end, function()
			rec.off()
			S.RateLimit.clear(p)
		end)
		executed.timer = true
	end)

	-- SAFE-05: the kill-switch refusals through the real Guard and handlers --------------------------------

	t.test(
		"SAFE-05 engine: kill-switch refusals are class paused, told once, change nothing (KillSwitchRefusalsArePausedClass)",
		function()
			local ctx = setup(false)
			local S, p = ctx.S, ctx.p
			local KS = S.KillSwitch
			local fails = {}
			local k = newCheck(S, fails)
			local savedPorts = KS.ports()
			local function failing(): (boolean, any)
				return false, "held (SecurityFuzz)"
			end
			S.Trade.clearForTests(p)
			-- one call: exactly one refusal `reason` / `class` from the handler (not Guard's argument check), its
			-- log line and one client notice (none of these words is quiet)
			local function expectRefusal(name: string, args: Args, reason: string, class: string)
				local r0, l0, n0 = #k.rec.refusals, #k.rec.logs, #k.rec.notices
				local before = S.Guard.stats(name)
				local err, yielded = send(S, name, p, args)
				local reached = S.Guard.stats(name).handled - before.handled
				local one = oneRefusal(since(k.rec.refusals, r0), p, name, reason, class)
				local where = `{name} {reason}`
				if err or yielded then
					k.fail(`{where}: {err or "yielded"}`)
				elseif one ~= "" then
					k.fail(`{where}: {one}`)
				elseif reached ~= 1 then
					k.fail(`{where}: the handler ran {reached} times`)
				elseif table.concat(since(k.rec.logs, l0), "|") ~= `ActionRejected {name} {reason} ({p.Name})` then
					k.fail(`{where}: logged "{table.concat(since(k.rec.logs, l0), "|")}"`)
				elseif #k.rec.notices - n0 ~= 1 then
					k.fail(`{where}: {#k.rec.notices - n0} client notices`)
				end
			end
			local TRADE_STEPS: { { any } } = {
				{ "TradeInvite", P(p.UserId) },
				{ "TradeRespond", P("qa-no-invite", true) },
				{ "TradeSetOffer", P({ NO_UID }) },
				{ "TradeReady", P(true, 0) },
				{ "TradeConfirm", P(0) },
			}
			local before: any = nil
			guarded(function()
				KS.hold(true)
				KS.setPorts({ record = failing, mirror = failing, config = failing })
				KS.reset() -- a fresh server: no kill state read yet
				t.expect(KS.known()).toBe(false)
				before = snapshot(S)
				local restoreClock = fullBuckets(S)
				local ok, err = S.Guard.muted(function()
					-- fail-closed before the first read: trading is "starting"
					for _, step in TRADE_STEPS do
						expectRefusal(step[1], step[2], "starting", "paused")
					end
					-- fail-open: renaming is not refused by its switch (its own check refuses the unknown pet)
					expectRefusal("PetRename", P(NO_UID, "Bob"), "not owned", "forge")
					-- every mechanic switch on (one newer record, as Systems/KillSwitch reads it)
					local sw = {}
					for _, id in { "trade", "release", "evolve", "rename", "shop", "vipDaily" } do
						sw[id] = { on = true, scope = "all", by = 1, reason = "SecurityFuzz", at = os.time() }
					end
					if not KS.ingest("record", true, { v = 1, rev = 1001, sw = sw }) then
						k.fail("the kill record was not taken")
					end
					for _, step in TRADE_STEPS do
						expectRefusal(step[1], step[2], "paused", "paused")
					end
					expectRefusal("PetAction", P("release", { NO_UID }), "paused", "paused")
					expectRefusal("PetAction", P("evolve", { NO_UID, `{NO_UID}-2`, `{NO_UID}-3` }), "paused", "paused")
					expectRefusal("PetRename", P(NO_UID, "Bob"), "paused", "paused")
					expectRefusal("ShopAction", P("buy", "coinsS"), "paused", "paused") -- no prompt
					expectRefusal("ShopAction", P("vipDaily"), "paused", "paused")
				end, k.rec.sinks)
				restoreClock()
				if not ok then
					k.fail(`the test's own code failed: {err}`)
				end
				t.expect(compare(before, snapshot(S))).toBe(nil)
				drain()
				t.expect(compare(before, snapshot(S), nil, true)).toBe(nil)
			end, function()
				k.rec.off()
				KS.setPorts(savedPorts)
				KS.reset()
				KS.hold(false)
				KS.step() -- restore the real ports before the next engine suite
				S.Trade.clearForTests(p)
				S.RateLimit.setClock(os.clock)
				S.RateLimit.clear(p)
			end)
			t.expect(table.concat(fails, "\n")).toBe("")
			executed.killSwitch = true
		end
	)

	-- Acceptance: every case ran (a run with players that skipped or failed a case fails here too).
	t.test("SAFE-01 SecurityFuzz requires executed cases", function()
		if not RunService:IsRunning() or #Players:GetPlayers() == 0 then
			t.skip("no player: nothing ran (Edit mode, Open Cloud)")
		end
		local missing = {}
		for _, case in CASES do
			if not executed[case] then
				table.insert(missing, case)
			end
		end
		t.expect(table.concat(missing, ", ")).toBe("")
	end)
end
