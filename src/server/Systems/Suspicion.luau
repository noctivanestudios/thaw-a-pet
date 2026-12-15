--!strict
-- Suspicion signals and score on the game server (GAME_SPEC §4 Security "Detection: signals and score", spec
-- rev 166, R49; SAFE-03; docs/notes/ANTICHEAT-RBAC-166.md 4.1). Config/Security holds the numbers,
-- Logic/SuspicionLogic the rules; this module owns each player's record and feeds it.
--
-- * Sources (hooks connected in `start`; each `from*` function is what its hook calls, so the offline specs
--   drive the same code): Guard refusals of class args and forge (`net.args`, `net.forge`) and its rate
--   windows (`net.flood`); Movement samples (`move.teleport`) and R21 returns (`move.return`); Ice's replay
--   corrections (`thaw.replay`, `thaw.rate`); Catch's reach ticks (`catch.reach`); Trade's anomalies (hard
--   `trade.anomaly`). Later features call `Suspicion.signal` (SAFE-04 econ, SAFE-07 `pet.dupe`, INV-02
--   `item.drift`). Stale, error and paused refusals and the device trust level never add points.
-- * Lag rules (move and thaw): the ping now and in the last LAG_HOLD s, the spawn grace (Movement.sincePlaced)
--   and server hitches (a Heartbeat frame over HITCH_FRAME) are read when the signal happens.
-- * Store: ThawPet_<channel>_Security_v1 key S_<UserId>, read once at join (signals wait in a queue until it
--   arrives, also when the player leaves first); written on a tier crossing, a hard signal, and at leave when
--   the points added since the last write reach LEAVE_MOVE; at most once per WRITE_GAP s. Each write replays
--   this session's counted signals onto the stored record inside UpdateAsync (SuspicionLogic.rebase), so
--   another server's or the admin place's write is merged, never overwritten, and a failed read never
--   becomes a fresh record. The session's number comes from the stored record at its first write (by its
--   session key), so two joins that read the same revision count as two sessions; every signal carries a
--   sequence, so a write retried after a failure that did commit adds nothing twice. A record that reaches
--   review or restrict (crossed here, or first seen in the merge) puts the player on the `review` list, and
--   a crossing only the merge shows is told to the listeners too.
-- * Studio keeps everything in memory (never written, no effects); QA `suspicion <user>` shows it. Tests opt
--   in with `setTestMode` (a store port, effects). Staff are not exempt.
-- * Effects: `onCase` and `onTier` listeners (SAFE-06 freezes, SAFE-10 restricts and ban-wave candidates)
--   hear hard-signal cases and tier crossings on live servers only. Nothing here bans or kicks.
-- * Tuning: the experience config JSON key `security_tuning` (SuspicionLogic.tune; an invalid value is
--   ignored and logged, the last valid one stays).

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Security = require(script.Parent.Parent.Config.Security)
local SuspicionLogic = require(script.Parent.Parent.Logic.SuspicionLogic)
local StorePort = require(script.Parent.Parent.Data.StorePort)

local Suspicion = {}

type Record = SuspicionLogic.Record
type Result = SuspicionLogic.Result
type Event = SuspicionLogic.Event
export type Opts = SuspicionLogic.Opts

type Queued = { id: string, opts: Opts, t: number, resolved: ((Result) -> ())? }

type State = {
	player: Player,
	userId: number,
	session: number,
	rec: Record,
	loaded: boolean,
	queue: { Queued },
	key: string, -- this join's session key (SuspicionLogic.rebase hands out its number by it)
	seq: number, -- the newest event's sequence
	sentQ: number, -- the newest sequence handed to a write (events up to it are never changed again)
	pending: { Event }, -- counted signals since the last write, in sequence (replayed by the next write)
	pendingPts: number,
	reviewDue: string?, -- a crossing into review or restrict waits to be put on the review list
	reviewRetry: string?, -- tier already saved but still missing from the review list
	lastWrite: number?, -- env.now() when the last write started
	dueAt: number?,
	writing: boolean,
	gone: boolean,
	writes: number,
	trust: string?,
	flood: { [string]: { number } },
	replay: { [string]: { number } },
	excess: { [string]: { { t: number, a: number } } },
	reach: SuspicionLogic.Reach,
	lagUntil: number,
}

-- This server's id for session keys: its JobId, or a GUID made once where there is none (Studio).
local serverId: string? = nil
local keySeq = 0
local function serverIdOf(): string
	if not serverId then
		local job = (game :: any).JobId
		serverId = if type(job) == "string" and job ~= "" then job else HttpService:GenerateGUID(false)
	end
	return serverId :: string
end

-- Engine seams (tests replace them).
Suspicion.env = {
	now = function(): number
		return os.time()
	end,
	clock = function(): number
		return os.clock()
	end,
	studio = function(): boolean
		return RunService:IsStudio()
	end,
	ping = function(player: Player): number?
		local ok, v = pcall(function(): number
			return player:GetNetworkPing()
		end)
		return if ok and type(v) == "number" then v else nil
	end,
	-- seconds since the last spawn, respawn or server move (Systems/Movement; set in `start`)
	sincePlaced = function(_player: Player): number?
		return nil
	end,
	-- Player.DeviceTrustLevel's name: context only (stored with the record, never scored)
	trust = function(player: Player): string?
		local ok, v = pcall(function(): string
			return (player :: any).DeviceTrustLevel.Name
		end)
		return if ok and type(v) == "string" then v else nil
	end,
	-- a key no other join of this player has: the server, the join time and a counter
	sessionKey = function(_player: Player): string
		keySeq += 1
		return `{serverIdOf()}:{os.time()}:{keySeq}`
	end,
	spawn = function(fn: () -> ())
		task.spawn(fn)
	end,
	wait = function(seconds: number)
		task.wait(seconds)
	end,
	config = function(): any
		return game:GetService("ConfigService")
	end,
	log = function(line: string)
		print(line)
	end,
	warn = function(line: string)
		warn(line)
	end,
	-- a config value: a JSON string is decoded, anything else passes (ConfigService may give either)
	decode = function(value: any): (boolean, any)
		if type(value) ~= "string" then
			return true, value
		end
		local ok, decoded = pcall(function(): any
			return game:GetService("HttpService"):JSONDecode(value)
		end)
		return ok, decoded
	end,
}

local states: { [Player]: State } = {}
local memory: { [number]: Record } = {} -- memory-only mode: records kept across rejoins on this server
local cfg: SuspicionLogic.Cfg = SuspicionLogic.defaults()
local hitchAt = -math.huge
local hardListeners: { (Player, string, string, string?) -> () } = {}
function Suspicion.onHard(fn: (Player, string, string, string?) -> ())
	table.insert(hardListeners, fn)
end

local caseListeners: { (Player, SuspicionLogic.Case) -> () } = {}
local tierListeners: { (Player, string, Result) -> () } = {}

-- Mode: nil = the default (live: the channel's store and effects; Studio: memory only, no effects).
type Mode = { port: StorePort.Port?, effects: boolean }
local testMode: Mode? = nil
local livePort: StorePort.Port? = nil

local function isTestable(): boolean
	return not RunService:IsRunning() or RunService:IsStudio()
end

-- Tests and Studio QA: `{ port = StorePort.memory(...), effects = true }` writes to that port and lets the
-- listeners hear; `{}` is memory only; nil restores the default. Refused on a live server.
function Suspicion.setTestMode(mode: { port: StorePort.Port?, effects: boolean? }?)
	assert(isTestable(), "Suspicion.setTestMode is for Studio and offline tests")
	testMode = if mode then { port = mode.port, effects = mode.effects == true } else nil
end

local function currentPort(): StorePort.Port?
	if testMode then
		return testMode.port
	end
	if Suspicion.env.studio() then
		return nil -- Studio: memory only (spec: never persisted)
	end
	if not livePort then
		local PlayerData = require(script.Parent.Parent.Data.PlayerData) :: any
		livePort = StorePort.dataStore(PlayerData.NAMES.security)
	end
	return livePort
end

local function effectsOn(): boolean
	if testMode then
		return testMode.effects
	end
	return not Suspicion.env.studio()
end

-- What the server is doing with records: "store", "memory".
function Suspicion.mode(): string
	return if currentPort() then "store" else "memory"
end

local function keyOf(userId: number): string
	return `{Security.KEY_PREFIX}{userId}`
end
Suspicion.keyOf = keyOf

-- Tuning ----------------------------------------------------------------------------------------------------

-- A `security_tuning` value (JSON string or decoded table; nil = no key: the defaults). A valid one replaces
-- the effective config; an invalid one is ignored (the last valid config stays) and logged. (ok, errors)
function Suspicion.setTuning(value: any): (boolean, { string })
	local decoded, parsed = Suspicion.env.decode(value)
	if not decoded then
		local errs = { `not JSON ({tostring(parsed)})` }
		Suspicion.env.warn(`[Suspicion] {Security.CONFIG_KEY} ignored: {errs[1]}`)
		return false, errs
	end
	local next, errors = SuspicionLogic.tune(parsed)
	if not next then
		Suspicion.env.warn(`[Suspicion] {Security.CONFIG_KEY} ignored: {table.concat(errors, "; ")}`)
		return false, errors
	end
	cfg = next
	if value ~= nil then
		Suspicion.env.log(`[Suspicion] {Security.CONFIG_KEY} applied`)
	end
	return true, errors
end

function Suspicion.config(): SuspicionLogic.Cfg
	return cfg
end

-- Effects ---------------------------------------------------------------------------------------------------

-- `fn(player, case)` when a hard signal opened a case (SAFE-06 freezes the asset in `case.r`). Live only.
function Suspicion.onCase(fn: (Player, SuspicionLogic.Case) -> ()): () -> ()
	table.insert(caseListeners, fn)
	return function()
		local i = table.find(caseListeners, fn)
		if i then
			table.remove(caseListeners, i)
		end
	end
end

-- `fn(player, tier, result)` when a player's tier rises (SAFE-10: restrict is the automatic trade restriction
-- when Config/Security AUTO_RESTRICT is on, and a ban-wave candidate a human confirms). Live only.
function Suspicion.onTier(fn: (Player, string, Result) -> ()): () -> ()
	table.insert(tierListeners, fn)
	return function()
		local i = table.find(tierListeners, fn)
		if i then
			table.remove(tierListeners, i)
		end
	end
end

local function tell(fn: () -> ())
	local ok, err = pcall(function()
		fn()
	end)
	if not ok then
		Suspicion.env.warn(`[Suspicion] listener failed: {err}`)
	end
end

-- Context and lag ---------------------------------------------------------------------------------------------

-- A server frame of `dt` seconds (Heartbeat): a long one starts a hitch.
function Suspicion.noteFrame(dt: number)
	if dt > Security.HITCH_FRAME then
		hitchAt = Suspicion.env.clock()
	end
end

function Suspicion.hitching(): boolean
	return Suspicion.env.clock() - hitchAt <= Security.HITCH_HOLD
end

-- Reads the ping (a reading over the limit holds LAG_HOLD s).
local function lagOf(st: State): (number?, boolean)
	local ping = Suspicion.env.ping(st.player)
	local t = Suspicion.env.clock()
	if ping ~= nil and not (ping <= cfg.pingMax) then
		st.lagUntil = t + Security.LAG_HOLD
	end
	return ping, t < st.lagUntil
end

local function ctxOf(st: State): SuspicionLogic.Ctx
	local ping, lagged = lagOf(st)
	return {
		ping = ping,
		lagged = lagged,
		sincePlaced = Suspicion.env.sincePlaced(st.player),
		hitch = Suspicion.hitching(),
		trust = st.trust,
	}
end

-- Players -----------------------------------------------------------------------------------------------------

local function newState(player: Player): State
	return {
		player = player,
		userId = player.UserId,
		session = 0,
		rec = SuspicionLogic.empty(),
		loaded = false,
		queue = {},
		key = string.sub(Suspicion.env.sessionKey(player), 1, Security.KEY_MAX),
		seq = 0,
		sentQ = 0,
		pending = {},
		pendingPts = 0,
		reviewDue = nil,
		reviewRetry = nil,
		lastWrite = nil,
		dueAt = nil,
		writing = false,
		gone = false,
		writes = 0,
		trust = nil,
		flood = {},
		replay = {},
		excess = {},
		reach = { t = 0 },
		lagUntil = -math.huge,
	}
end

local process: (st: State, id: string, opts: Opts, now: number) -> Result
local finish: (st: State) -> ()

local function loaded(st: State, rec: Record)
	st.rec = rec
	st.session = SuspicionLogic.begin(rec)
	st.loaded = true
	local queue = st.queue
	st.queue = {}
	for _, q in queue do
		local result = process(st, q.id, q.opts, q.t)
		if q.resolved then
			q.resolved(result)
		end
	end
end

-- A player joined: their record is read once (memory only: the one this server kept).
function Suspicion.join(player: Player)
	if states[player] then
		return
	end
	local st = newState(player)
	states[player] = st
	st.trust = Suspicion.env.trust(player)
	local port = currentPort()
	if not port then
		local kept = memory[st.userId]
		loaded(st, if kept then kept else SuspicionLogic.empty())
		return
	end
	Suspicion.env.spawn(function()
		local ok, value = port.get(keyOf(st.userId))
		if states[player] ~= st then
			return
		end
		if not ok then
			Suspicion.env.warn(
				`[Suspicion] record of {st.userId} not read: this session's signals merge at the next write`
			)
		end
		loaded(st, SuspicionLogic.read(if ok then value else nil))
		if st.gone then
			finish(st) -- left while the read was out: the queued signals were counted above
		end
	end)
end

-- Writes ------------------------------------------------------------------------------------------------------

local function schedule(st: State)
	if not currentPort() then
		return
	end
	local now = Suspicion.env.now()
	local at = if st.lastWrite then math.max(now, st.lastWrite + Security.WRITE_GAP) else now
	st.dueAt = if st.dueAt then math.min(st.dueAt, at) else at
end

local function writeReview(port: StorePort.Port, st: State, tier: string, now: number): boolean
	local ok = port.update(Security.REVIEW_KEY, function(old: any): any
		return SuspicionLogic.reviewAdd(old, st.userId, tier, now)
	end)
	if not ok then
		Suspicion.env.warn(`[Suspicion] review list write for {st.userId} failed; retried with the next write`)
	end
	return ok
end

local function tellTier(st: State, res: Result)
	if not effectsOn() then
		return
	end
	for _, fn in tierListeners do
		tell(function()
			fn(st.player, res.to, res)
		end)
	end
end

local function write(st: State)
	local port = currentPort()
	if not port or st.writing then
		return
	end
	st.writing = true
	st.dueAt = nil
	local now = Suspicion.env.now()
	st.lastWrite = now
	local events, pts = st.pending, st.pendingPts
	st.pending, st.pendingPts = {}, 0
	if #events > 0 then
		st.sentQ = math.max(st.sentQ, events[#events].q)
	end
	local key, trust = st.key, st.trust
	local reviewDue = st.reviewDue
	local reviewRetry = st.reviewRetry
	local writeCfg = cfg
	st.reviewDue = nil
	Suspicion.env.spawn(function()
		local written: Record? = nil
		local number, before = st.session, "none"
		local blockedUntil: number? = nil
		local mergedPeak: string? = nil
		local ok = port.update(keyOf(st.userId), function(old: any): any
			local stored = SuspicionLogic.read(old)
			local allowedAt = stored.writtenAt + Security.WRITE_GAP
			-- Another server may have saved after this one read, including while this request was waiting.
			if now < allowedAt then
				blockedUntil = allowedAt
				written = nil
				return nil
			end
			blockedUntil = nil
			local merged, n, b, peak, replayPeak = SuspicionLogic.rebase(stored, writeCfg, events, key, now)
			mergedPeak = SuspicionLogic.reviewPeak(peak, replayPeak)
			merged.rev += 1
			merged.writtenAt = now
			merged.dtl = trust -- context only (device trust level), never scored
			written, number, before = merged, n, b
			return SuspicionLogic.forStore(merged)
		end, st.userId)
		local rec = written
		if ok and rec then
			st.writes += 1
			local rank = SuspicionLogic.RANK
			local known = SuspicionLogic.tierOf(st.rec, cfg, now) -- what this server had counted
			st.session = number
			-- the session goes on from what was stored, plus what arrived during the write
			local copy = SuspicionLogic.read(StorePort.deepCopy(rec))
			st.rec = (SuspicionLogic.rebase(copy, cfg, st.pending, key, now))
			local to = SuspicionLogic.tierOf(rec, cfg, now)
			-- on the review list: a crossing counted here, or a tier the merge reached first (another server's
			-- signals, a read that failed)
			local reviewTier = SuspicionLogic.reviewPeak(reviewRetry, reviewDue)
			reviewTier = SuspicionLogic.reviewPeak(reviewTier, mergedPeak)
			if rank[to] > rank[before] then
				reviewTier = SuspicionLogic.reviewPeak(reviewTier, to)
			end
			if reviewTier then
				if writeReview(port, st, reviewTier, now) then
					st.reviewRetry = nil
				else
					st.reviewRetry = reviewTier
					schedule(st)
				end
			end
			if rank[to] > rank[known] then
				Suspicion.env.log(`[Suspicion] {st.userId} merged record: {known} -> {to}`)
				tellTier(st, {
					ok = true,
					why = nil,
					pts = 0,
					hard = false,
					case = nil,
					from = known,
					to = to,
					crossed = true,
					restrict = to == "restrict" and rank[before] < rank.restrict,
				})
			end
		else
			if not (ok and blockedUntil) then
				Suspicion.env.warn(`[Suspicion] record of {st.userId} not written; retried in {Security.WRITE_GAP} s`)
			end
			-- the same events (same sequences) go again: if this write did commit, the next one skips them
			for i, e in events do
				table.insert(st.pending, i, e)
			end
			st.pendingPts += pts
			st.reviewDue = SuspicionLogic.reviewPeak(st.reviewDue, reviewDue)
			if ok and blockedUntil then
				st.dueAt = math.max(blockedUntil, st.dueAt or now)
			else
				schedule(st)
			end
		end
		st.writing = false
		if st.gone and states[st.player] == st then
			finish(st)
		end
	end)
end

-- Runs the writes that are due (once a second in `start`; tests call it). Returns how many started.
function Suspicion.step(): number
	local now = Suspicion.env.now()
	local started = 0
	for _, st in states do
		if not st.gone then
			lagOf(st) -- a high ping is noticed even between signals
		end
		if st.dueAt and now >= st.dueAt and not st.writing then
			write(st)
			started += 1
		end
	end
	return started
end

-- After a leave: the state goes once nothing is due, being written or still being read; a leave write
-- when the points since the last write reach LEAVE_MOVE.
finish = function(st: State)
	if st.dueAt or st.writing or not st.loaded then
		return -- the due write runs (or the read returns and counts the queue); this runs again after it
	end
	if st.pendingPts >= Security.LEAVE_MOVE then
		schedule(st)
	else
		states[st.player] = nil
	end
end

-- A player left: a write when one is due or the points since the last write reach LEAVE_MOVE (memory only:
-- the record stays on this server). A read still out keeps the state: its queued signals are counted
-- when it returns, then the same rule applies.
function Suspicion.leave(player: Player)
	local st = states[player]
	if not st then
		return
	end
	st.gone = true
	if not currentPort() then
		memory[st.userId] = st.rec
		states[player] = nil
		return
	end
	finish(st)
end

-- Signals -----------------------------------------------------------------------------------------------------

process = function(st: State, id: string, opts: Opts, now: number): Result
	local res = SuspicionLogic.add(st.rec, cfg, id, now, st.session, opts)
	if not res.ok then
		return res
	end
	local count = if opts.count == nil then 1 else opts.count :: number
	if res.pts > 0 or res.hard then
		st.seq += 1
		table.insert(st.pending, { s = id, t = now, k = count, q = st.seq, r = SuspicionLogic.ref(opts.ref) })
		st.pendingPts += res.pts
	else
		-- held by its cap: only the count goes to the store (joined to the newest such event not yet sent)
		local last = st.pending[#st.pending]
		if last and last.z and last.s == id and last.q > st.sentQ then
			last.k += count
		else
			st.seq += 1
			table.insert(st.pending, { s = id, t = now, k = count, q = st.seq, z = true })
		end
	end
	local rank = SuspicionLogic.RANK
	if res.crossed or res.hard or #st.pending > 4 * Security.LOG_MAX then
		schedule(st)
	end
	if res.crossed and rank[res.to] >= rank.review then
		st.reviewDue = SuspicionLogic.reviewPeak(st.reviewDue, res.to)
	end
	if res.crossed or res.hard then
		Suspicion.env.log(
			`[Suspicion] {st.userId} {id} +{res.pts}: score {math.floor(SuspicionLogic.score(st.rec, cfg, now) + 0.5)}, {res.from} -> {res.to}{if res.case
				then ` (case {res.case.id})`
				else ""}{if res.restrict then " (ban-wave candidate)" else ""}`
		)
	end
	if effectsOn() then
		if res.hard then
			local caseId = res.caseId or "c" .. tostring(st.rec.cn)
			for _, fn in hardListeners do
				tell(function()
					fn(st.player, id, caseId, SuspicionLogic.ref(opts.ref))
				end)
			end
		end
		local case = res.case
		if case then
			for _, fn in caseListeners do
				tell(function()
					fn(st.player, case)
				end)
			end
		end
		if res.crossed then
			tellTier(st, res)
		end
	end
	return res
end

-- Adds a signal for an online player now. `opts.count` occurrences (default 1), `opts.ref` a reference (a
-- remote and reason, a trade id, a pet uid; no personal data), `opts.ctx` the lag context (the sources fill
-- it for move and thaw). Before the record has been read the signal waits (QUEUE_MAX per player).
-- Returns the result, or nil and why ("no player", "queued", "queue full").
function Suspicion.enforcing(): boolean
	return effectsOn()
end

function Suspicion.signal(player: Player, id: string, opts: Opts?, resolved: ((Result) -> ())?): (Result?, string?)
	local st = states[player]
	if not st or st.gone then
		return nil, "no player"
	end
	local o: Opts = opts or {}
	if not st.loaded then
		if #st.queue >= Security.QUEUE_MAX then
			return nil, "queue full"
		end
		table.insert(st.queue, { id = id, opts = o, t = Suspicion.env.now(), resolved = resolved })
		return nil, "queued"
	end
	return process(st, id, o, Suspicion.env.now()), nil
end

-- Sources (what each hook calls) ------------------------------------------------------------------------------

-- Guard.onReject: (player, remote, reason, count, class). Only args and forge score.
function Suspicion.fromRefusal(player: Player, remote: string, reason: string, count: number, class: string)
	local id = SuspicionLogic.fromRefusal(class)
	if id then
		Suspicion.signal(player, id, { count = count, ref = `{remote}:{reason}` })
	end
end

-- Guard.onRateWindow: FLOOD_WINDOWS windows of one remote within FLOOD_SPAN s are one `net.flood`.
function Suspicion.fromRateWindow(player: Player, remote: string)
	local st = states[player]
	if
		st
		and SuspicionLogic.burst(st.flood, remote, Suspicion.env.clock(), Security.FLOOD_SPAN, Security.FLOOD_WINDOWS)
	then
		Suspicion.signal(player, "net.flood", { ref = remote })
	end
end

-- Movement.onSampled: one sample over TELEPORT_FACTOR x the most an honest one moves.
function Suspicion.fromSample(player: Player, move: number, walk: number, dt: number)
	local st = states[player]
	if st and SuspicionLogic.teleport(move, walk, dt, Security.TELEPORT_FACTOR) then
		Suspicion.signal(player, "move.teleport", { ctx = ctxOf(st), ref = `{math.floor(move)}` })
	end
end

-- Movement.onReturned: an R21 return (why "movement"; R13 zone and outside returns are not signals).
function Suspicion.fromReturn(player: Player, why: string)
	local st = states[player]
	if st and why == "movement" then
		Suspicion.signal(player, "move.return", { ctx = ctxOf(st) })
	end
end

-- Ice.onCorrection: replay corrections (REPLAY_REASONS) and the beam seconds a scaled report claimed past
-- the bank. Under the lag rules nothing is tallied.
function Suspicion.fromCorrection(player: Player, reason: string, excess: number)
	local st = states[player]
	if not st then
		return
	end
	local ctx = ctxOf(st)
	if not SuspicionLogic.counts(cfg, "thaw.replay", ctx) then
		return
	end
	local t = Suspicion.env.clock()
	if
		Security.REPLAY_REASONS[reason]
		and SuspicionLogic.burst(st.replay, "replay", t, Security.REPLAY_SPAN, Security.REPLAY_LIMIT + 1)
	then
		Suspicion.signal(player, "thaw.replay", { ctx = ctx })
	end
	if
		reason == "scaled"
		and SuspicionLogic.excess(st.excess, "beam", t, excess, Security.RATE_SPAN, Security.RATE_EXCESS)
	then
		Suspicion.signal(player, "thaw.rate", { ctx = ctx })
	end
end

-- Catch.onReach: REACH_HOLD s in a row in net range with no ground within reach.
function Suspicion.fromReach(player: Player, beyond: boolean, dt: number)
	local st = states[player]
	if st and SuspicionLogic.reach(st.reach, beyond, dt, Security.REACH_HOLD) then
		Suspicion.signal(player, "catch.reach")
	end
end

-- Trade.onAnomaly: the giver of a pet that was gone at apply (hard).
function Suspicion.fromTradeAnomaly(player: Player, tradeId: string, _missing: { string }?)
	Suspicion.signal(player, "trade.anomaly", { ref = tradeId })
end

-- Reads ------------------------------------------------------------------------------------------------------

-- What QA and the engine specs read: the score now, tier, categories, sessions, counts, newest log entries,
-- cases, the store mode and writes.
function Suspicion.snapshot(target: Player | number): { [string]: any }?
	local st: State? = nil
	local rec: Record? = nil
	if type(target) == "number" then
		for _, s in states do
			if s.userId == target then
				st = s
			end
		end
		rec = if st then st.rec else memory[target]
	else
		st = states[target]
		rec = if st then st.rec else memory[target.UserId]
	end
	if not rec then
		return nil
	end
	local r = rec :: Record
	local now = Suspicion.env.now()
	local cats = {}
	for c, x in r.cat do
		cats[c] = math.floor(SuspicionLogic.decay(x, now - r.at, cfg.halfLifeDays) * 100) / 100
	end
	local log = {}
	for i = math.max(1, #r.log - 9), #r.log do
		table.insert(log, table.clone(r.log[i]))
	end
	return {
		score = math.floor(SuspicionLogic.score(r, cfg, now) * 100) / 100,
		tier = SuspicionLogic.tierOf(r, cfg, now),
		categories = SuspicionLogic.categories(r, cfg, now),
		sessions = SuspicionLogic.sessions(r, now),
		cats = cats,
		counts = table.clone(r.cnt),
		log = log,
		cases = table.clone(r.cases),
		candidate = r.cand == true,
		mode = Suspicion.mode(),
		loaded = if st then st.loaded else true,
		writes = if st then st.writes else 0,
		pendingPts = if st then st.pendingPts else 0,
		session = if st then st.session else nil,
	}
end

-- The live record (tests).
function Suspicion.recordOf(player: Player): Record?
	local st = states[player]
	return if st then st.rec else nil
end

-- Tests and Studio QA: forget selected players (default all), their memory records, the tuning and the hitch.
function Suspicion.reset(participants: { Player }?)
	if participants then
		for _, player in participants do
			states[player] = nil
			memory[player.UserId] = nil
		end
	else
		table.clear(states)
		table.clear(memory)
	end
	cfg = SuspicionLogic.defaults()
	hitchAt = -math.huge
end

-- Studio QA ---------------------------------------------------------------------------------------------------

local function qa(cmd: any, a: any, b: any, c: any): any
	local QA = require(script.Parent.QA) :: any
	if cmd == "signal" then
		local p = if type(a) == "number" then Players:GetPlayerByUserId(a) else nil
		if not p or not QA.allowed(Suspicion.env.studio(), p.UserId) then
			return "refused"
		end
		local res, why = Suspicion.signal(p, b, { count = if type(c) == "number" then c else nil })
		return res or why
	elseif cmd == "tune" then
		local ok, errors = Suspicion.setTuning(a)
		return { ok = ok, errors = errors }
	elseif cmd == "reset" then
		Suspicion.reset()
		for _, p in Players:GetPlayers() do
			Suspicion.join(p)
		end
		return true
	end
	local userId = if type(cmd) == "number" then cmd else if type(a) == "number" then a else nil
	if userId == nil then
		local first = Players:GetPlayers()[1]
		userId = if first then first.UserId else nil
	end
	return if userId then Suspicion.snapshot(userId :: number) or "no record" else "no player"
end

-- Live --------------------------------------------------------------------------------------------------------

function Suspicion.watchConfig()
	local snapshot: ConfigSnapshot? = nil
	local attempt = 0
	while not snapshot do
		local ok, s = pcall(function(): ConfigSnapshot
			return Suspicion.env.config():GetConfigAsync()
		end)
		if ok then
			snapshot = s
		else
			attempt += 1
			if attempt == 1 or attempt % 10 == 0 then
				Suspicion.env.warn(`[Suspicion] experience config unavailable (attempt {attempt}): {s}`)
			end
			Suspicion.env.wait(Security.CONFIG_RETRY[math.min(attempt, #Security.CONFIG_RETRY)])
		end
	end
	local snap = snapshot :: ConfigSnapshot
	Suspicion.setTuning(snap:GetValue(Security.CONFIG_KEY))
	snap.UpdateAvailable:Connect(function()
		local ok, value = pcall(function(): any
			snap:Refresh()
			return snap:GetValue(Security.CONFIG_KEY)
		end)
		if ok then
			Suspicion.setTuning(value)
		else
			Suspicion.env.warn(`[Suspicion] config refresh failed: {value}`)
		end
	end)
end

-- Mark every tracked session gone and drain reads and writes until Roblox's shutdown budget expires.
-- Entries that still need a write beyond the 60 s gap are reported rather than silently dropped.
function Suspicion.close(waitBudget: number)
	for p in states do
		Suspicion.leave(p)
	end
	local deadline = Suspicion.env.clock() + waitBudget
	while Suspicion.env.clock() < deadline do
		Suspicion.step()
		local remaining = deadline - Suspicion.env.clock()
		local busy = false
		for _, st in states do
			if
				st.writing
				or (not st.loaded and #st.queue > 0)
				or (st.dueAt and st.dueAt <= Suspicion.env.now() + remaining)
			then
				busy = true
				break
			end
		end
		if not busy or remaining <= 0 then
			break
		end
		Suspicion.env.wait(math.min(0.5, remaining))
	end
	for _, st in states do
		if st.dueAt or st.writing or (not st.loaded and #st.queue > 0) then
			Suspicion.env.warn(`[Suspicion] record of {st.userId} did not finish writing at shutdown`)
		end
	end
end

function Suspicion.start()
	local Guard = require(script.Parent.Parent.Net.Guard) :: any
	local Movement = require(script.Parent.Movement) :: any
	local Ice = require(script.Parent.Ice) :: any
	local Catch = require(script.Parent.Catch) :: any
	local Trade = require(script.Parent.Trade) :: any
	Suspicion.env.sincePlaced = function(player: Player): number?
		return Movement.sincePlaced(player)
	end
	Guard.onReject(Suspicion.fromRefusal)
	Guard.onRateWindow(Suspicion.fromRateWindow)
	Movement.onSampled(Suspicion.fromSample)
	Movement.onReturned(Suspicion.fromReturn)
	Ice.onCorrection(Suspicion.fromCorrection)
	Catch.onReach(Suspicion.fromReach)
	Trade.onAnomaly(Suspicion.fromTradeAnomaly)
	RunService.Heartbeat:Connect(Suspicion.noteFrame)
	Players.PlayerAdded:Connect(Suspicion.join)
	Players.PlayerRemoving:Connect(Suspicion.leave)
	for _, p in Players:GetPlayers() do
		Suspicion.join(p)
	end
	task.spawn(Suspicion.watchConfig)
	task.spawn(function()
		while true do
			task.wait(1)
			local ok, err = pcall(Suspicion.step)
			if not ok then
				Suspicion.env.warn(`[Suspicion] step failed: {err}`)
			end
		end
	end)
	game:BindToClose(function()
		Suspicion.close(Security.SHUTDOWN_WAIT)
	end)
	local QA = require(script.Parent.QA) :: any
	QA.register(
		"suspicion",
		"suspicion [userId] | 'signal' userId id count? | 'tune' json | 'reset': the suspicion score (Studio: memory only)",
		qa
	)
end

return Suspicion
