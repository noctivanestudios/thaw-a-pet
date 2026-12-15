--!strict
-- Suspicion score rules (GAME_SPEC §4 Security "Detection: signals and score", spec rev 166, R49; SAFE-03;
-- docs/notes/ANTICHEAT-RBAC-166.md 4.1). Pure: no services, no Instances, no clock of its own (every
-- function takes `now`, os.time seconds). Systems/Suspicion owns the per-player state and calls these;
-- tests/Suspicion.spec drives them with fixture streams.
--
-- * A signal adds its weight, at most its cap per CAP_WINDOW s (rolling) per signal.
-- * The score is the decayed sum of those points (half-life HALF_LIFE_DAYS); so is each category's sum.
-- * Tiers: watch, review, restrict. Restrict also needs RESTRICT_CATEGORIES categories (each at least
--   CATEGORY_MIN decayed points) and RESTRICT_SESSIONS sessions with scored signals (within SESSION_DAYS);
--   otherwise a score over the restrict tier stays at review. A hard signal opens a case.
-- * Lag rules: move and thaw signals are not counted under high ping, in the spawn grace or a hitch.
--   The device trust level is context only: it never changes a count or a point.
-- * Never a ban: the result only says which tier the player is in and whether a case opened.

local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Security = require(ServerScriptService.Server.Config.Security)
local VoucherConfig = require(ReplicatedStorage.Shared.Config.Vouchers)
local MoveLogic = require(ReplicatedStorage.Shared.Logic.MoveLogic)

local SuspicionLogic = {}

local DAY = 86400

export type Signal = Security.Signal

export type Cfg = {
	signals: { [string]: Signal },
	tiers: { watch: number, review: number, restrict: number },
	halfLifeDays: number,
	restrictCategories: number,
	restrictSessions: number,
	pingMax: number,
	spawnGrace: number,
	autoRestrict: boolean,
}

-- One scored signal in the record (the LOG_MAX newest): signal, time, points, session number, reference.
export type Entry = { s: string, t: number, p: number, n: number, r: string? }
export type Case = { id: string, s: string, t: number, r: string? }
-- A session that wrote: its key (unique per join), the number the store gave it, the newest event of it
-- merged (its sequence) and when it last wrote.
export type SessionKey = { k: string, n: number, q: number, t: number, peak: string? }
export type Record = {
	v: number,
	rev: number, -- writes so far (Systems/Suspicion bumps it)
	writtenAt: number, -- last committed S_ write, shared by every server
	sc: number, -- score at `at`
	at: number, -- os.time the score and category sums were decayed to
	cat: { [string]: number }, -- category sums at `at`
	tier: string, -- tier after the newest signal
	sn: number, -- session numbers handed out (each join's first write takes the next, inside UpdateAsync)
	sk: { SessionKey }, -- the KEYS_MAX sessions that wrote last
	ss: { { n: number, t: number } }, -- sessions with scored signals: number and newest signal time
	win: { [string]: { { t: number, p: number } } }, -- cap windows: points per signal in the last CAP_WINDOW s
	cnt: { [string]: number }, -- occurrences counted per signal (scored or capped)
	log: { Entry },
	cases: { Case },
	cn: number, -- cases opened so far (ids "c<n>"); extra hard signals past CASES_MAX only count here
	cand: boolean?, -- ban-wave candidate (reached restrict once; SAFE-10 reads it, a human confirms)
	rat: number?, -- when restrict was first reached
	[string]: any, -- fields later features own (sanctions, SAFE-10) pass through untouched
}

-- Context of one signal (Systems/Suspicion fills it from the engine).
export type Ctx = {
	ping: number?, -- Player:GetNetworkPing() now (s)
	lagged: boolean?, -- the ping was over the limit in the last LAG_HOLD s
	sincePlaced: number?, -- s since the last spawn, respawn or server move
	hitch: boolean?, -- a server frame over HITCH_FRAME ended less than HITCH_HOLD s ago
	trust: string?, -- Player.DeviceTrustLevel name: context only, never scored
}

export type Opts = { count: number?, ref: string?, ctx: Ctx? }

export type Result = {
	caseId: string?,
	ok: boolean, -- false: refused (why) or not counted under the lag rules (why = "ping" | "spawn" | "hitch")
	why: string?,
	pts: number, -- points added (0 when capped)
	hard: boolean,
	case: Case?, -- the case a hard signal opened
	from: string, -- tier before (decayed to now)
	to: string, -- tier after
	crossed: boolean, -- `to` is above `from`
	restrict: boolean, -- restrict reached for the first time (ban-wave candidate marked)
}

local function finite(x: any): boolean
	return type(x) == "number" and x == x and math.abs(x) ~= math.huge
end
SuspicionLogic.finite = finite

local function isInt(x: any): boolean
	return finite(x) and x == math.floor(x)
end

-- Config ----------------------------------------------------------------------------------------------------

local function cloneSignals(src: { [string]: Signal }): { [string]: Signal }
	local out = {}
	for id, s in src do
		out[id] = { cat = s.cat, w = s.w, cap = s.cap, hard = s.hard }
	end
	return out
end

-- The effective config with no tuning: Config/Security as it is.
function SuspicionLogic.defaults(): Cfg
	return {
		signals = cloneSignals(Security.SIGNALS),
		tiers = { watch = Security.TIERS.watch, review = Security.TIERS.review, restrict = Security.TIERS.restrict },
		halfLifeDays = Security.HALF_LIFE_DAYS,
		restrictCategories = Security.RESTRICT_CATEGORIES,
		restrictSessions = Security.RESTRICT_SESSIONS,
		pingMax = Security.PING_MAX,
		spawnGrace = Security.SPAWN_GRACE,
		autoRestrict = Security.AUTO_RESTRICT,
	}
end

local function inRange(x: any, lo: number, hi: number): boolean
	return finite(x) and x >= lo and x <= hi
end

-- A `security_tuning` value (the decoded JSON object) applied over the defaults. All or nothing: any invalid
-- field makes the whole value invalid (nil, the reasons), so a half-applied value never mixes old and new
-- thresholds. nil (no key) gives the defaults. Shape:
--   { "signals": { "<id>": { "w": n, "cap": n } }, "tiers": { "watch": n, "review": n, "restrict": n },
--     "halfLifeDays": n, "restrictCategories": n, "restrictSessions": n, "pingMax": n, "spawnGrace": n,
--     "autoRestrict": bool }
function SuspicionLogic.tune(value: any): (Cfg?, { string })
	local cfg = SuspicionLogic.defaults()
	local errors: { string } = {}
	if value == nil then
		return cfg, errors
	end
	if type(value) ~= "table" then
		return nil, { "not an object" }
	end
	for key, v in value do
		if key == "signals" then
			if type(v) ~= "table" then
				table.insert(errors, "signals: not an object")
				continue
			end
			for id, entry in v do
				local sig = if type(id) == "string" then cfg.signals[id] else nil
				if not sig then
					table.insert(errors, `signals.{tostring(id)}: unknown signal`)
					continue
				end
				if type(entry) ~= "table" then
					table.insert(errors, `signals.{id}: not an object`)
					continue
				end
				for field, n in entry do
					if field == "w" then
						if inRange(n, 0, Security.WEIGHT_MAX) then
							sig.w = n
						else
							table.insert(errors, `signals.{id}.w: not a number in 0..{Security.WEIGHT_MAX}`)
						end
					elseif field == "cap" then
						if inRange(n, 0, Security.CAP_MAX) then
							sig.cap = n
						else
							table.insert(errors, `signals.{id}.cap: not a number in 0..{Security.CAP_MAX}`)
						end
					else
						table.insert(errors, `signals.{id}.{tostring(field)}: unknown field`)
					end
				end
			end
		elseif key == "tiers" then
			if type(v) ~= "table" then
				table.insert(errors, "tiers: not an object")
				continue
			end
			for name, n in v do
				if name ~= "watch" and name ~= "review" and name ~= "restrict" then
					table.insert(errors, `tiers.{tostring(name)}: unknown tier`)
				elseif not (finite(n) and n > 0 and n <= Security.TIER_MAX) then
					table.insert(errors, `tiers.{name}: not a number in (0, {Security.TIER_MAX}]`)
				else
					(cfg.tiers :: any)[name] = n
				end
			end
		elseif type(key) == "string" and Security.TUNABLE[key] then
			local rule = Security.TUNABLE[key]
			if rule.bool then
				if type(v) == "boolean" then
					(cfg :: any)[key] = v
				else
					table.insert(errors, `{key}: not a boolean`)
				end
			elseif inRange(v, rule.min :: number, rule.max :: number) and (not rule.int or isInt(v)) then
				(cfg :: any)[key] = v
			else
				table.insert(
					errors,
					`{key}: not {if rule.int then "a whole number" else "a number"} in {rule.min}..{rule.max}`
				)
			end
		else
			table.insert(errors, `{tostring(key)}: unknown field`)
		end
	end
	-- consistency of the merged result
	local t = cfg.tiers
	if not (t.watch < t.review and t.review < t.restrict) then
		table.insert(errors, "tiers: watch < review < restrict does not hold")
	end
	for id, sig in cfg.signals do
		if sig.w > 0 and sig.cap < sig.w then
			table.insert(errors, `signals.{id}: cap below its weight`)
		end
		if sig.hard and sig.w < t.review then
			table.insert(errors, `signals.{id}: a hard signal must reach review alone (w >= {t.review})`)
		end
	end
	if #errors > 0 then
		table.sort(errors)
		return nil, errors
	end
	return cfg, errors
end

-- Records ---------------------------------------------------------------------------------------------------

function SuspicionLogic.empty(): Record
	return {
		v = Security.RECORD_VERSION,
		rev = 0,
		writtenAt = 0,
		sc = 0,
		at = 0,
		cat = {},
		tier = "none",
		sn = 0,
		ss = {},
		sk = {},
		win = {},
		cnt = {},
		log = {},
		cases = {},
		cn = 0,
	}
end

local function nonNeg(x: any): number
	return if finite(x) and x >= 0 then x else 0
end

local RANK: { [string]: number } = {}
for i, name in Security.TIER_ORDER do
	RANK[name] = i
end
SuspicionLogic.RANK = RANK

-- Preserve the highest crossing through decay. Only the review entry uses
-- this value. Access checks and restrictions still read the current score.
function SuspicionLogic.reviewPeak(current: string?, incoming: string?): string?
	if incoming and RANK[incoming] >= RANK.review and (not current or RANK[incoming] > RANK[current]) then
		return incoming
	end
	return current
end

-- A reference: at most REF_MAX characters of [%w%-_:.@ ] (a remote and reason, a trade id, a pet uid).
function SuspicionLogic.ref(r: any): string?
	if type(r) ~= "string" or r == "" then
		return nil
	end
	local clean = string.gsub(r, "[^%w%-_:%.@ ]", "?")
	return string.sub(clean, 1, Security.REF_MAX)
end

local function refOk(r: any): boolean
	return r == nil or (type(r) == "string" and #r <= Security.REF_MAX)
end

-- The writer only emits sanitized references (no '~'). Repeated long refs
-- share one copy within this record. Cases stay self-contained for staff and
-- previous readers preserve the optional dictionary and compact string refs.
function SuspicionLogic.forStore(rec: Record): Record
	if #rec.log < 2 or rec.logRefs ~= nil then
		return rec
	end
	local counts: { [string]: number } = {}
	for _, e in rec.log do
		local r = e.r
		if r and string.sub(r, 1, 1) == "~" then
			return rec -- unknown encoding, never reinterpret a literal
		end
		if r and #r >= 16 and SuspicionLogic.ref(r) == r then
			counts[r] = (counts[r] or 0) + 1
		end
	end
	local refs: { string } = {}
	local aliases: { [string]: string } = {}
	local log = table.clone(rec.log)
	local saved = 0
	for i, e in rec.log do
		local r = e.r
		if r and (counts[r] or 0) > 1 then
			local alias = aliases[r]
			if not alias then
				table.insert(refs, r)
				alias = "~" .. #refs
				aliases[r] = alias
				saved -= #r + 3
			end
			local row = table.clone(e)
			row.r = alias
			log[i] = row
			saved += #r - #alias
		end
	end
	if saved <= 16 then
		return rec
	end
	local packed = table.clone(rec)
	packed.log = log
	packed.logRefs = refs
	return packed
end

-- A stored value as a record: unknown or malformed fields of ours go back to their defaults; fields other
-- features own pass through. Never raises.
function SuspicionLogic.read(raw: any): Record
	local rec = SuspicionLogic.empty()
	if type(raw) ~= "table" then
		return rec
	end
	for k, v in raw do
		if type(k) == "string" and (rec :: any)[k] == nil and k ~= "cand" and k ~= "rat" and k ~= "logRefs" then
			(rec :: any)[k] = v
		end
	end
	rec.rev = if isInt(raw.rev) and raw.rev >= 0 then raw.rev else 0
	rec.writtenAt = nonNeg(raw.writtenAt)
	rec.sc = nonNeg(raw.sc)
	rec.at = nonNeg(raw.at)
	rec.sn = if isInt(raw.sn) and raw.sn >= 0 then raw.sn else 0
	rec.cn = if isInt(raw.cn) and raw.cn >= 0 then raw.cn else 0
	rec.tier = if type(raw.tier) == "string" and RANK[raw.tier] then raw.tier else "none"
	rec.cand = if raw.cand == true then true else nil
	rec.rat = if finite(raw.rat) then raw.rat else nil
	if type(raw.cat) == "table" then
		for _, c in Security.CATEGORIES do
			local x = raw.cat[c]
			if finite(x) and x > 0 then
				rec.cat[c] = x
			end
		end
	end
	if type(raw.ss) == "table" then
		for _, e in raw.ss do
			if type(e) == "table" and isInt(e.n) and e.n > 0 and finite(e.t) then
				table.insert(rec.ss, { n = e.n, t = e.t })
			end
		end
	end
	if type(raw.sk) == "table" then
		for _, e in raw.sk do
			if
				type(e) == "table"
				and type(e.k) == "string"
				and #e.k > 0
				and #e.k <= Security.KEY_MAX
				and isInt(e.n)
				and e.n > 0
				and isInt(e.q)
				and e.q >= 0
				and finite(e.t)
			then
				local peak = if e.peak == "review" or e.peak == "restrict" then e.peak else nil
				table.insert(rec.sk, { k = e.k, n = e.n, q = e.q, t = e.t, peak = peak })
			end
		end
	end
	if type(raw.win) == "table" then
		for id, list in raw.win do
			if type(id) == "string" and Security.SIGNALS[id] and type(list) == "table" then
				local out = {}
				for _, e in list do
					if type(e) == "table" and finite(e.t) and finite(e.p) and e.p > 0 then
						table.insert(out, { t = e.t, p = e.p })
					end
				end
				if #out > 0 then
					rec.win[id] = out
				end
			end
		end
	end
	if type(raw.cnt) == "table" then
		for id, n in raw.cnt do
			if type(id) == "string" and Security.SIGNALS[id] and isInt(n) and n > 0 then
				rec.cnt[id] = n
			end
		end
	end
	if type(raw.log) == "table" then
		for _, e in raw.log do
			if
				type(e) == "table"
				and type(e.s) == "string"
				and Security.SIGNALS[e.s]
				and finite(e.t)
				and finite(e.p)
				and isInt(e.n)
				and refOk(e.r)
			then
				local ref = e.r
				if ref and type(raw.logRefs) == "table" and string.match(ref, "^~%d%d?$") then
					local value = raw.logRefs[tonumber(string.sub(ref, 2)) :: number]
					if type(value) == "string" and refOk(value) and SuspicionLogic.ref(value) == value then
						ref = value
					end
				end
				table.insert(rec.log, { s = e.s, t = e.t, p = e.p, n = e.n, r = ref })
			end
		end
	end
	if type(raw.cases) == "table" then
		for _, c in raw.cases do
			if
				type(c) == "table"
				and type(c.id) == "string"
				and type(c.s) == "string"
				and finite(c.t)
				and refOk(c.r)
			then
				table.insert(rec.cases, table.clone(c))
			end
		end
	end
	return rec
end

-- Score -----------------------------------------------------------------------------------------------------

-- `value` decayed over `dt` seconds with this half-life (days). dt <= 0 leaves it.
function SuspicionLogic.decay(value: number, dt: number, halfLifeDays: number): number
	if not (dt > 0) then
		return value
	end
	return value * 0.5 ^ (dt / (halfLifeDays * DAY))
end

-- The score at `now` (decayed from the record's `at`).
function SuspicionLogic.score(rec: Record, cfg: Cfg, now: number): number
	return SuspicionLogic.decay(rec.sc, now - rec.at, cfg.halfLifeDays)
end

-- Categories whose decayed points are at least CATEGORY_MIN at `now`.
function SuspicionLogic.categories(rec: Record, cfg: Cfg, now: number): number
	local n = 0
	for _, x in rec.cat do
		if SuspicionLogic.decay(x, now - rec.at, cfg.halfLifeDays) >= Security.CATEGORY_MIN then
			n += 1
		end
	end
	return n
end

-- Sessions whose newest scored signal is at most SESSION_DAYS old at `now`.
function SuspicionLogic.sessions(rec: Record, now: number): number
	local n = 0
	for _, e in rec.ss do
		if now - e.t <= Security.SESSION_DAYS * DAY then
			n += 1
		end
	end
	return n
end

function SuspicionLogic.tierOf(rec: Record, cfg: Cfg, now: number): string
	local s = SuspicionLogic.score(rec, cfg, now)
	local t = cfg.tiers
	if
		s >= t.restrict
		and SuspicionLogic.categories(rec, cfg, now) >= cfg.restrictCategories
		and SuspicionLogic.sessions(rec, now) >= cfg.restrictSessions
	then
		return "restrict"
	elseif s >= t.review then
		return "review"
	elseif s >= t.watch then
		return "watch"
	end
	return "none"
end

-- Decays the score and the category sums to `now` (never backwards: a clock behind `at` leaves them).
local function settle(rec: Record, cfg: Cfg, now: number)
	if now > rec.at then
		local dt = now - rec.at
		rec.sc = SuspicionLogic.decay(rec.sc, dt, cfg.halfLifeDays)
		for c, x in rec.cat do
			rec.cat[c] = SuspicionLogic.decay(x, dt, cfg.halfLifeDays)
		end
		rec.at = now
	end
end

-- Points this signal may still add at `now` (its cap less its points in the last CAP_WINDOW s). Prunes.
function SuspicionLogic.capLeft(rec: Record, cfg: Cfg, id: string, now: number): number
	local sig = cfg.signals[id]
	local list = rec.win[id]
	local used = 0
	if list then
		local kept: { { t: number, p: number } } = {}
		for _, e in list do
			if e.t > now - Security.CAP_WINDOW then
				table.insert(kept, e)
				used += e.p
			end
		end
		if #kept > 0 then
			rec.win[id] = kept
		else
			rec.win[id] = nil
		end
	end
	return math.max(0, sig.cap - used)
end

-- Whether a signal counts under the lag rules (move and thaw only). (counts, why)
function SuspicionLogic.counts(cfg: Cfg, id: string, ctx: Ctx?): (boolean, string?)
	local sig = cfg.signals[id]
	if not sig or not Security.LAG_CATEGORIES[sig.cat] or ctx == nil then
		return true, nil
	end
	if ctx.hitch then
		return false, "hitch"
	end
	if ctx.sincePlaced ~= nil and not (ctx.sincePlaced >= cfg.spawnGrace) then
		return false, "spawn"
	end
	if ctx.lagged or (ctx.ping ~= nil and not (ctx.ping <= cfg.pingMax)) then
		return false, "ping"
	end
	return true, nil
end

local function refused(rec: Record, cfg: Cfg, now: number, why: string): Result
	local tier = if finite(now) then SuspicionLogic.tierOf(rec, cfg, now) else rec.tier
	return {
		ok = false,
		why = why,
		pts = 0,
		hard = false,
		case = nil,
		from = tier,
		to = tier,
		crossed = false,
		restrict = false,
	}
end

-- Adds one signal (or `count` of them) at `now` in session `session`. Refuses unknown ids, times and
-- sessions that are not whole non-negative numbers, and counts that are not 1..1000 (NaN, negative,
-- fractional). Mutates `rec`.
function SuspicionLogic.add(rec: Record, cfg: Cfg, id: any, now: any, session: any, opts: Opts?): Result
	local o: Opts = opts or {}
	if type(id) ~= "string" or cfg.signals[id] == nil then
		return refused(rec, cfg, if finite(now) then now else rec.at, "unknown")
	end
	if not (finite(now) and now >= 0) then
		return refused(rec, cfg, rec.at, "time")
	end
	if not (isInt(session) and session >= 1) then
		return refused(rec, cfg, now, "session")
	end
	local count = if o.count == nil then 1 else o.count
	if not (isInt(count) and count >= 1 and count <= 1000) then
		return refused(rec, cfg, now, "count")
	end
	local counted, lagWhy = SuspicionLogic.counts(cfg, id, o.ctx)
	if not counted then
		return refused(rec, cfg, now, lagWhy :: string)
	end
	local sig = cfg.signals[id]
	local from = SuspicionLogic.tierOf(rec, cfg, now)
	settle(rec, cfg, now)
	local pts = math.min(sig.w * count, SuspicionLogic.capLeft(rec, cfg, id, now))
	rec.cnt[id] = (rec.cnt[id] or 0) + count
	local ref = SuspicionLogic.ref(o.ref)
	if pts > 0 then
		-- A merge can replay evidence older than the stored score. Value it at the same timestamp.
		local settledPoints = SuspicionLogic.decay(pts, rec.at - now, cfg.halfLifeDays)
		rec.sc += settledPoints
		rec.cat[sig.cat] = (rec.cat[sig.cat] or 0) + settledPoints
		local list = rec.win[id] or {}
		table.insert(list, { t = now, p = pts })
		rec.win[id] = list
		table.insert(rec.log, { s = id, t = now, p = pts, n = session, r = ref })
		while #rec.log > Security.LOG_MAX do
			table.remove(rec.log, 1)
		end
		local found = false
		for _, e in rec.ss do
			if e.n == session then
				e.t = math.max(e.t, now)
				found = true
			end
		end
		if not found then
			table.insert(rec.ss, { n = session, t = now })
			table.sort(rec.ss, function(a, b)
				return a.t < b.t
			end)
			while #rec.ss > Security.SESSIONS_MAX do
				table.remove(rec.ss, 1)
			end
		end
	end
	local case: Case? = nil
	if sig.hard then
		rec.cn += 1
		local opened: Case = { id = "c" .. rec.cn, s = id, t = now, r = ref }
		if #rec.cases < Security.CASES_MAX then
			case = opened
			table.insert(rec.cases, case :: Case)
		elseif id == "item.drift" and ref then
			-- Never evict a general case to admit an item review. Each SKU and
			-- origin has only one current excess, with its own bounded slot.
			local origin, key = string.match(ref, "^(%a+):([%w_%-]+)$")
			if key and VoucherConfig.byKey[key] and (origin == "earned" or origin == "paid") then
				local ext: any = rec
				local slots = ext.itemDrifts or {}
				case = opened
				slots[ref] = case
				ext.itemDrifts = slots
			end
		end
	end
	local to = SuspicionLogic.tierOf(rec, cfg, now)
	rec.tier = to
	local restrict = false
	if to == "restrict" and not rec.cand then
		rec.cand = true
		rec.rat = now
		restrict = true
	end
	return {
		ok = true,
		why = nil,
		pts = pts,
		hard = sig.hard == true,
		case = case,
		caseId = if sig.hard then `c{rec.cn}` else nil,
		from = from,
		to = to,
		crossed = RANK[to] > RANK[from],
		restrict = restrict,
	}
end

-- A provisional session number for a record just read (the one after every number handed out so far): what
-- the session's signals count under until its first write. Never stored: the write hands out the real
-- one (`rebase`), since another join may have read the same record.
function SuspicionLogic.begin(rec: Record): number
	rec.sn += 1
	return rec.sn
end

-- A counted signal kept until the next write (Systems/Suspicion): replayed onto the stored record inside
-- the write's UpdateAsync, so a record another server or the admin place wrote meanwhile is merged, never
-- overwritten. `q`: its sequence in the session (rising); `z`: an occurrence its cap held (adds its count
-- only, never points).
export type Event = { s: string, t: number, k: number, q: number, r: string?, z: boolean? }

-- The stored entry of session `key`, made (with the next session number) when the session has none.
local function slotOf(rec: Record, key: string, now: number): SessionKey
	for _, e in rec.sk do
		if e.k == key then
			return e
		end
	end
	rec.sn += 1
	local slot = { k = key, n = rec.sn, q = 0, t = now }
	table.insert(rec.sk, slot)
	return slot
end

-- `events` of session `key` replayed onto `stored` at write time `now` (lag rules already applied when they
-- were counted). The session's number comes from the record (`slotOf`), so two sessions that read the same
-- revision get two numbers; events at or below the session's merged sequence are skipped, so a write
-- retried after a failure that did commit merges nothing twice. Returns the record, the session's number,
-- the tier before the merge, the highest new review crossing and a previously committed crossing
-- for a batch whose acknowledgement was lost. A transform that never committed leaves no such marker.
function SuspicionLogic.rebase(
	stored: Record,
	cfg: Cfg,
	events: { Event },
	key: string,
	now: number
): (Record, number, string, string?, string?)
	local peak: string? = nil
	local before = SuspicionLogic.tierOf(stored, cfg, now)
	local slot = slotOf(stored, key, now)
	local savedSequence = slot.q
	local replayPeak: string? = nil
	for _, e in events do
		if e.q == savedSequence then
			replayPeak = slot.peak
		end
		if e.q > slot.q then
			if e.z then
				if cfg.signals[e.s] and isInt(e.k) and e.k > 0 then
					stored.cnt[e.s] = (stored.cnt[e.s] or 0) + e.k
				end
			else
				local signal = SuspicionLogic.add(stored, cfg, e.s, e.t, slot.n, { count = e.k, ref = e.r })
				if signal.crossed then
					peak = SuspicionLogic.reviewPeak(peak, signal.to)
				end
			end
			slot.q = e.q
		end
	end
	if slot.q > savedSequence then
		-- A retry can also contain fresh events. Keep the older crossing until the
		-- whole batch is acknowledged, including across a second lost response.
		slot.peak = SuspicionLogic.reviewPeak(replayPeak, peak)
	end
	slot.t = math.max(slot.t, now)
	table.sort(stored.sk, function(a, b)
		return a.t < b.t
	end)
	while #stored.sk > Security.KEYS_MAX do
		table.remove(stored.sk, 1)
	end
	return stored, slot.n, before, peak, replayPeak
end

-- Review list ---------------------------------------------------------------------------------------------

export type ReviewEntry = { u: number, t: string, at: number }

-- The `review` key's value with `userId` (now at `tier`) moved to the newest end; entries older than
-- REVIEW_DAYS are pruned and only the REVIEW_MAX newest kept.
function SuspicionLogic.reviewAdd(
	value: any,
	userId: number,
	tier: string,
	now: number
): { v: number, list: { ReviewEntry } }
	local list: { ReviewEntry } = {}
	if type(value) == "table" and type(value.list) == "table" then
		for _, e in value.list do
			if
				type(e) == "table"
				and isInt(e.u)
				and e.u ~= userId
				and type(e.t) == "string"
				and finite(e.at)
				and now - e.at <= Security.REVIEW_DAYS * DAY
			then
				table.insert(list, { u = e.u, t = e.t, at = e.at })
			end
		end
	end
	table.insert(list, { u = userId, t = tier, at = now })
	while #list > Security.REVIEW_MAX do
		table.remove(list, 1)
	end
	return { v = 1, list = list }
end

-- Detectors -------------------------------------------------------------------------------------------------

-- The signal a Guard refusal class is (Net/Contracts classes): args and forge only. Rate refusals feed
-- `net.flood` through their windows; stale, error and paused never score.
function SuspicionLogic.fromRefusal(class: string): string?
	if class == "args" then
		return "net.args"
	elseif class == "forge" then
		return "net.forge"
	end
	return nil
end

-- `need` events of `key` within `span` s (now included): true once, then the key starts over.
function SuspicionLogic.burst(
	tally: { [string]: { number } },
	key: string,
	now: number,
	span: number,
	need: number
): boolean
	if not finite(now) then
		return false
	end
	local kept: { number } = {}
	local prev: { number } = tally[key] or {}
	for _, t in prev do
		if t > now - span then
			table.insert(kept, t)
		end
	end
	table.insert(kept, now)
	if #kept >= need then
		tally[key] = nil
		return true
	end
	tally[key] = kept
	return false
end

-- Amounts of `key` within `span` s adding up to more than `limit`: true once, then the key starts over.
function SuspicionLogic.excess(
	sums: { [string]: { { t: number, a: number } } },
	key: string,
	now: number,
	amount: number,
	span: number,
	limit: number
): boolean
	if not (finite(now) and finite(amount) and amount > 0) then
		return false
	end
	local kept: { { t: number, a: number } } = {}
	local total = 0
	local prev: { { t: number, a: number } } = sums[key] or {}
	for _, e in prev do
		if e.t > now - span then
			table.insert(kept, e)
			total += e.a
		end
	end
	table.insert(kept, { t = now, a = amount })
	total += amount
	if total > limit then
		sums[key] = nil
		return true
	end
	sums[key] = kept
	return false
end

-- A movement sample (Systems/Movement) over `factor` x the most an honest one can move: the full budget at
-- this walk speed (MoveLogic.cap) plus the sample's refill. A move that is not a finite number counts.
function SuspicionLogic.teleport(move: number, walk: number, dt: number, factor: number): boolean
	if move ~= move or move == math.huge then
		return true
	end
	local w = if finite(walk) then math.max(0, walk) else 0
	local refill = w * MoveLogic.SLACK * (if finite(dt) then math.max(0, dt) else 0)
	return move > factor * (MoveLogic.cap(w) + refill)
end

-- Catch reach: seconds in a row the owner was in net range with no ground within reach. True once `hold`
-- is reached (then it starts over); any tick with ground resets it.
export type Reach = { t: number }
function SuspicionLogic.reach(track: Reach, beyond: boolean, dt: number, hold: number): boolean
	if not beyond or not finite(dt) or dt < 0 then
		track.t = 0
		return false
	end
	track.t += dt
	if track.t >= hold - 1e-9 then -- ten 0.1 s ticks add up to a hair under 1
		track.t = 0
		return true
	end
	return false
end

return SuspicionLogic
