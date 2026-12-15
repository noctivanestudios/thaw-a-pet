--!strict
-- Live operations (GAME_SPEC §4 LiveOps, spec rev 164, OPS-01..OPS-04): server-wide boosts, events triggered
-- from the admin place, announcements and their schedule. Pure: the record shape, validation, the caps,
-- repeat windows, stacking and which ops are due. Systems/LiveOps applies them on every game server; the
-- admin place edits the record (DataStore `ThawPet_<channel>_LiveOps_v1`, key `ops`, the source of truth)
-- and pings the servers through MessagingService (best effort; servers also re-read the record).
--
-- Stacking (economy safety, decided by the coordinator, owner to confirm): a live boost is one more
-- Config/Modifiers-style entry on an existing stat, so the stat's own cap still clamps the total (Coins x6
-- COIN_MULT_CAP, thaw speed x40 SPEED_CAP). Two live boosts of one kind never stack: the larger multiplier
-- applies. Each kind has a maximum multiplier (MAX below, at most x2); with every pass, boost and the
-- Festival a Coins total stays under the x6 cap as before.

local Biomes = require(script.Parent.Parent.Config.Biomes)
local WeatherData = require(script.Parent.Parent.Config.WeatherData)

local LiveOpsLogic = {}

LiveOpsLogic.VERSION = 1
LiveOpsLogic.KEY = "ops" -- the record's key in the live-ops store

-- Boost kinds: the stat each one multiplies and its largest multiplier.
export type BoostKind = { id: string, stat: string, max: number }
LiveOpsLogic.BOOSTS = {
	coins = { id = "coins", stat = "coinMult", max = 2 }, -- catch rewards and exhibit income (as the Festival)
	thaw = { id = "thaw", stat = "thawSpeed", max = 2 }, -- melt speed (as Heat Rush)
	catch = { id = "catch", stat = "ringRate", max = 1.5 }, -- the catch ring fills faster
	income = { id = "income", stat = "incomeBoost", max = 2 }, -- exhibit income only (as Income Rush)
} :: { [string]: BoostKind }
LiveOpsLogic.BOOST_ORDER = { "coins", "thaw", "catch", "income" }
LiveOpsLogic.MULT_MIN = 1.25
LiveOpsLogic.MULT_STEP = 0.25

LiveOpsLogic.MIN_SECONDS = 60
-- Leave at least five seconds after the longest normal poll before a window closes.
LiveOpsLogic.POLL_MAX = 45
LiveOpsLogic.DELIVERY_MARGIN = LiveOpsLogic.POLL_MAX + 5
LiveOpsLogic.MAX_SECONDS = 72 * 3600 -- one boost window
LiveOpsLogic.MAX_REPEAT_SECONDS = 90 * 86400 -- how far a repeat may run
LiveOpsLogic.MAX_AHEAD = 60 * 86400 -- how far ahead an op may be scheduled
LiveOpsLogic.EVENT_WINDOW = 120 -- s an event or announcement stays due (a server that hears it later skips it)
LiveOpsLogic.TEXT_MAX = 140
LiveOpsLogic.REASON_MIN = 5
LiveOpsLogic.REASON_MAX = 200
LiveOpsLogic.MAX_OPS = 40
LiveOpsLogic.KEEP_ENDED = 86400 -- ended ops stay listed this long
LiveOpsLogic.REPEATS = { none = 0, daily = 86400, weekly = 7 * 86400 } :: { [string]: number }
-- s between reads of the experience config (the `liveops_paused` kill switch) until one succeeds; the last
-- one repeats (Codex audit 2026-12-09 M2: one failed read used to leave the switch unwatched until restart)
LiveOpsLogic.CONFIG_RETRY = { 2, 5, 10, 20, 30, 60 }

-- Events the admin place can trigger (Systems/LiveOps calls each system's own start path; zone-gated
-- announcements stay as the systems send them, rev 158). `override`: the trigger bends a rule and needs the
-- admin's explicit override flag, which the audit log records.
export type EventSpec = { id: string, label: string, override: boolean }
LiveOpsLogic.EVENTS = {
	coreIce = { id = "coreIce", label = "Core Ice (hub crater, 30 s warning)", override = false },
	greatIce = { id = "greatIce", label = "Great Ice (Heartwood, 30 s warning)", override = false },
	comet = { id = "comet", label = "Comet (zone or random)", override = false },
	starfall = { id = "starfall", label = "Starfall comet (its pet is Starfall)", override = true },
	weather = { id = "weather", label = "Weather (kind, seconds)", override = false },
	aurora = { id = "aurora", label = "Aurora weather now (bends its night rule)", override = true },
	rareOpen = { id = "rareOpen", label = "End a zone's rare rests (R35)", override = true },
} :: { [string]: EventSpec }
LiveOpsLogic.EVENT_ORDER = { "coreIce", "greatIce", "comet", "starfall", "weather", "aurora", "rareOpen" }

export type Op = {
	id: string,
	kind: string, -- "boost" | "event" | "announce"
	by: number, -- admin UserId
	byName: string?,
	reason: string,
	created: number,
	start: number, -- os.time of the first window
	seconds: number, -- window length (boost); events and announcements use EVENT_WINDOW
	rep: string?, -- boosts: "none" | "daily" | "weekly"
	untilAt: number?, -- boosts with a repeat: no window starts at or after this
	boost: string?,
	mult: number?,
	name: string?, -- the boost's short title for players ("Weekend Rush"), filtered
	event: string?,
	args: { [string]: any }?,
	override: boolean?,
	text: string?, -- announcement, filtered by the admin place before it is stored
	job: string?, -- one server only (JobId); nil = every server
	cancelled: number?, -- os.time it was cancelled
	cancelledBy: number?,
}

export type Record = { v: number, rev: number, ops: { Op } }

local function finite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

local function whole(n: any): boolean
	return finite(n) and math.floor(n) == n
end

function LiveOpsLogic.empty(): Record
	return { v = LiveOpsLogic.VERSION, rev = 0, ops = {} }
end

-- Limit player-facing text by Unicode code points. Check the byte budget first.
function LiveOpsLogic.textFits(value: any, limit: number): boolean
	if type(value) ~= "string" or #value == 0 or #value > 4 * limit then
		return false
	end
	local n = utf8.len(value)
	return n ~= nil and n <= limit and string.find(value, "%S") ~= nil
end

-- Whether a multiplier is allowed for a boost kind: MULT_MIN..max in MULT_STEP steps.
function LiveOpsLogic.multOk(kind: string, mult: any): boolean
	local spec = LiveOpsLogic.BOOSTS[kind]
	if not spec or not finite(mult) then
		return false
	end
	return mult >= LiveOpsLogic.MULT_MIN and mult <= spec.max and mult % LiveOpsLogic.MULT_STEP == 0
end

-- Validates a new op (before it is stored). (true) or (false, reason).
function LiveOpsLogic.validate(op: any, now: number): (boolean, string?)
	if type(op) ~= "table" then
		return false, "shape"
	end
	if type(op.id) ~= "string" or #op.id < 4 or #op.id > 48 then
		return false, "id"
	end
	if type(op.reason) ~= "string" or #op.reason < LiveOpsLogic.REASON_MIN or #op.reason > LiveOpsLogic.REASON_MAX then
		return false, "reason must be 5-200 characters"
	end
	if not whole(op.by) or op.by <= 0 then
		return false, "admin"
	end
	if
		not whole(op.created)
		or not whole(op.start)
		or op.start < now - 60
		or op.start > now + LiveOpsLogic.MAX_AHEAD
	then
		return false, "start must be from now to 60 days ahead"
	end
	if op.job ~= nil and (type(op.job) ~= "string" or #op.job < 1 or #op.job > 64) then
		return false, "server"
	end
	if op.kind == "boost" then
		if type(op.boost) ~= "string" or not LiveOpsLogic.BOOSTS[op.boost] then
			return false, "boost kind"
		end
		if not LiveOpsLogic.multOk(op.boost, op.mult) then
			return false, `multiplier must be {LiveOpsLogic.MULT_MIN}-{LiveOpsLogic.BOOSTS[op.boost].max} in 0.25 steps`
		end
		if not whole(op.seconds) or op.seconds < LiveOpsLogic.MIN_SECONDS or op.seconds > LiveOpsLogic.MAX_SECONDS then
			return false, "duration must be 1 min to 72 h"
		end
		local rep = if op.rep == nil then "none" else op.rep
		local period = LiveOpsLogic.REPEATS[rep]
		if period == nil then
			return false, "repeat"
		end
		if period > 0 then
			if op.seconds > period then
				return false, "a repeating window must be shorter than its period"
			end
			if
				not whole(op.untilAt)
				or op.untilAt <= op.start
				or op.untilAt > op.start + LiveOpsLogic.MAX_REPEAT_SECONDS
			then
				return false, "repeat end must be within 90 days"
			end
		end
		if op.name ~= nil and not LiveOpsLogic.textFits(op.name, 32) then
			return false, "name"
		end
		return true, nil
	elseif op.kind == "event" then
		local spec = if type(op.event) == "string" then LiveOpsLogic.EVENTS[op.event] else nil
		if not spec then
			return false, "event"
		end
		if spec.override and op.override ~= true then
			return false, "this event bends a rule: tick Admin override"
		end
		return LiveOpsLogic.validateArgs(op.event, op.args)
	elseif op.kind == "announce" then
		if not LiveOpsLogic.textFits(op.text, LiveOpsLogic.TEXT_MAX) then
			return false, "text must be 1-140 characters"
		end
		return true, nil
	end
	return false, "kind"
end

-- Event arguments: comet/starfall {zone?}, weather {id, seconds?}, rareOpen {zone}, the rest {lead?}.
function LiveOpsLogic.validateArgs(event: string, args: any): (boolean, string?)
	if args ~= nil and type(args) ~= "table" then
		return false, "event arguments"
	end
	local a = if type(args) == "table" then args else {}
	if event == "coreIce" or event == "greatIce" then
		if a.lead ~= nil and (not finite(a.lead) or a.lead < 0 or a.lead > 60) then
			return false, "warning must be 0-60 s"
		end
	elseif event == "comet" or event == "starfall" then
		if a.zone ~= nil and (type(a.zone) ~= "string" or not Biomes.byId[a.zone]) then
			return false, "zone must be a biome id"
		end
	elseif event == "weather" or event == "aurora" then
		local id = if event == "aurora" then "aurora" else a.id
		if type(id) ~= "string" or not WeatherData.byId[id] then
			return false, "unknown weather"
		end
		if event == "weather" and id == "aurora" then
			return false, "use the Aurora event (it needs the override)"
		end
		if a.seconds ~= nil and (not whole(a.seconds) or a.seconds < 60 or a.seconds > 3600) then
			return false, "weather seconds must be 60-3600"
		end
	elseif event == "rareOpen" then
		if type(a.zone) ~= "string" or not (Biomes.byId[a.zone] or a.zone == "lobby") then
			return false, "zone must be a biome id or lobby"
		end
	else
		return false, "event"
	end
	return true, nil
end

-- Build only the selected operation's fields. The admin server supplies the
-- identity, clock, id and broadcast filter. No raw display text survives preview.
function LiveOpsLogic.prepare(
	args: any,
	id: string,
	by: number,
	now: number,
	filter: (string, number) -> string?
): (Op?, string?)
	if type(args) ~= "table" or type(args.kind) ~= "string" then
		return nil, "op"
	end
	local op: any = {
		id = id,
		by = by,
		reason = "preview",
		created = now,
		kind = args.kind,
		start = if args.start == nil then now else args.start,
		job = if args.job == "" then nil else args.job,
		seconds = LiveOpsLogic.EVENT_WINDOW,
	}
	if args.kind == "boost" then
		op.seconds, op.boost, op.mult = args.seconds, args.boost, args.mult
		op.rep = if args.rep == nil then "none" else args.rep
		if op.rep ~= "none" then
			op.untilAt = args.untilAt
		end
		if args.name ~= nil and args.name ~= "" then
			if not LiveOpsLogic.textFits(args.name, 32) then
				return nil, "name: at most 32 characters"
			end
			op.name = filter(args.name, by)
			if op.name == nil then
				return nil, "the text filter is unavailable: try again"
			end
		end
	elseif args.kind == "event" then
		op.event, op.override = args.event, args.override == true
		if args.args ~= nil and type(args.args) ~= "table" then
			return nil, "event arguments"
		end
		local a = args.args or {}
		if op.event == "coreIce" or op.event == "greatIce" then
			op.args = { lead = a.lead }
		elseif op.event == "weather" then
			op.args = { id = a.id, seconds = a.seconds }
		elseif op.event == "aurora" then
			op.args = { seconds = a.seconds }
		else
			op.args = { zone = a.zone }
		end
	elseif args.kind == "announce" then
		if not LiveOpsLogic.textFits(args.text, LiveOpsLogic.TEXT_MAX) then
			return nil, "text must be 1-140 characters"
		end
		op.text = filter(args.text, by)
		if op.text == nil then
			return nil, "the text filter is unavailable: try again"
		end
	end
	local ok, why = LiveOpsLogic.validate(op, now)
	return if ok then op else nil, why
end

-- Validate stored schedules against creation time. Comparing an ongoing
-- campaign's start to the current time would drop it on the next poll.
-- Readers can still run valid rows, writers must never discard damaged data.
function LiveOpsLogic.read(value: any): (Record, string?)
	if value == nil then
		return LiveOpsLogic.empty(), nil
	end
	if
		type(value) ~= "table"
		or value.v ~= LiveOpsLogic.VERSION
		or not whole(value.rev)
		or value.rev < 0
		or type(value.ops) ~= "table"
	then
		return LiveOpsLogic.empty(), "unsupported live-ops record"
	end
	local record = LiveOpsLogic.empty()
	record.rev = value.rev
	local seen: { [string]: boolean } = {}
	local issue: string? = nil
	for index, op in value.ops do
		if
			not whole(index)
			or index < 1
			or index > LiveOpsLogic.MAX_OPS
			or type(op) ~= "table"
			or not LiveOpsLogic.validate(op, op.created)
			or (op.cancelled ~= nil and not whole(op.cancelled))
			or seen[op.id]
		then
			issue = "invalid or duplicate live-ops entry"
			continue
		end
		seen[op.id] = true
		local row = table.clone(op)
		if row.kind ~= "boost" then
			row.seconds = LiveOpsLogic.EVENT_WINDOW
			row.rep, row.untilAt = nil, nil
		end
		table.insert(record.ops, row)
	end
	return record, issue
end

-- A delayed poll must never replace a newer cancellation delivered by a ping.
function LiveOpsLogic.reconcile(current: Record, value: any): (Record, string?)
	local nextRecord, issue = LiveOpsLogic.read(value)
	if nextRecord.rev < current.rev then
		return current, "stale live-ops revision"
	end
	return nextRecord, issue
end

-- Windows ------------------------------------------------------------------------------------------------

-- The window of a boost op that holds `now`: (true, from, to) or (false, next start or nil).
function LiveOpsLogic.windowAt(op: Op, now: number): (boolean, number?, number?)
	if op.cancelled then
		return false, nil, nil
	end
	local period = LiveOpsLogic.REPEATS[op.rep or "none"] or 0
	if period <= 0 then
		local to = op.start + op.seconds
		if now >= op.start and now < to then
			return true, op.start, to
		end
		return false, if now < op.start then op.start else nil, nil
	end
	local untilAt = op.untilAt or op.start
	if now < op.start then
		return false, op.start, nil
	end
	local k = math.floor((now - op.start) / period)
	local from = op.start + k * period
	if from < untilAt and now < from + op.seconds then
		return true, from, from + op.seconds
	end
	local nextFrom = from + period
	return false, if nextFrom < untilAt then nextFrom else nil, nil
end

-- Whether an op applies on this server (every server, or the one it names).
local function forServer(op: Op, jobId: string?): boolean
	return op.job == nil or op.job == jobId
end

export type Active = { kind: string, mult: number, endsAt: number, id: string, name: string? }

-- The boosts running now on this server: one per kind, the largest multiplier (ties: the later end).
function LiveOpsLogic.activeBoosts(record: Record, now: number, jobId: string?): { [string]: Active }
	local out: { [string]: Active } = {}
	for _, op in record.ops do
		if op.kind == "boost" and type(op.boost) == "string" and forServer(op, jobId) then
			local spec = LiveOpsLogic.BOOSTS[op.boost]
			local on, _, to = LiveOpsLogic.windowAt(op, now)
			if spec and on and to and LiveOpsLogic.multOk(op.boost, op.mult) then
				local mult = math.min(op.mult :: number, spec.max)
				local cur = out[op.boost]
				if cur == nil or mult > cur.mult or (mult == cur.mult and to > cur.endsAt) then
					out[op.boost] = { kind = op.boost, mult = mult, endsAt = to, id = op.id, name = op.name }
				end
			end
		end
	end
	return out
end

-- The active boosts as stat modifier entries (StatLogic reads them from the flags' `live` list; the stat
-- caps of Config/Modifiers clamp the totals).
function LiveOpsLogic.modifiers(active: { [string]: Active }): { { [string]: any } }
	local out = {}
	for _, kind in LiveOpsLogic.BOOST_ORDER do
		local a = active[kind]
		if a then
			table.insert(out, {
				id = `live.{kind}`,
				stat = LiveOpsLogic.BOOSTS[kind].stat,
				source = "liveops",
				when = "always",
				mult = a.mult,
			})
		end
	end
	return out
end

-- Event and announcement ops due on this server now that it has not run (`applied` by op id).
function LiveOpsLogic.due(record: Record, now: number, applied: { [string]: boolean }, jobId: string?): { Op }
	local out: { Op } = {}
	for _, op in record.ops do
		if
			(op.kind == "event" or op.kind == "announce")
			and not op.cancelled
			and not applied[op.id]
			and forServer(op, jobId)
			and now >= op.start
			and now < op.start + LiveOpsLogic.EVENT_WINDOW
		then
			table.insert(out, op)
		end
	end
	table.sort(out, function(a: Op, b: Op): boolean
		return a.start < b.start
	end)
	return out
end

-- Record edits (the admin place, inside UpdateAsync) --------------------------------------------------------

-- Whether an op is over (its last window or event window passed, or cancelled).
function LiveOpsLogic.ended(op: Op, now: number): boolean
	if op.cancelled then
		return true
	end
	if op.kind == "boost" then
		local on, nextFrom = LiveOpsLogic.windowAt(op, now)
		return not on and nextFrom == nil
	end
	return now >= op.start + LiveOpsLogic.EVENT_WINDOW
end

-- The status the console lists: "active", "scheduled", "ended", "cancelled".
function LiveOpsLogic.status(op: Op, now: number): string
	if op.cancelled then
		return "cancelled"
	end
	if op.kind == "boost" then
		local on, nextFrom = LiveOpsLogic.windowAt(op, now)
		if on then
			return "active"
		end
		return if nextFrom then "scheduled" else "ended"
	end
	if now < op.start then
		return "scheduled"
	end
	return if now < op.start + LiveOpsLogic.EVENT_WINDOW then "active" else "ended"
end

-- Drops ops that ended more than KEEP_ENDED ago.
function LiveOpsLogic.prune(record: Record, now: number): Record
	local ops: { Op } = {}
	for _, op in record.ops do
		local endAt: number
		if op.cancelled then
			endAt = op.cancelled
		elseif op.kind == "boost" then
			local period = LiveOpsLogic.REPEATS[op.rep or "none"] or 0
			local last = op.start
			if period > 0 and op.untilAt then
				-- untilAt is exclusive and need not align with a window.
				last += math.floor((op.untilAt - op.start - 1) / period) * period
			end
			endAt = last + op.seconds
		else
			endAt = op.start + LiveOpsLogic.EVENT_WINDOW
		end
		if now - endAt < LiveOpsLogic.KEEP_ENDED then
			table.insert(ops, op)
		end
	end
	return { v = LiveOpsLogic.VERSION, rev = record.rev, ops = ops }
end

-- The record with `op` added (the revision goes up). nil and why when it may not be added.
function LiveOpsLogic.add(old: any, op: Op, now: number): (Record?, string?)
	local ok, reason = LiveOpsLogic.validate(op, now)
	if not ok then
		return nil, reason
	end
	local current, issue = LiveOpsLogic.read(old)
	if issue then
		return nil, issue
	end
	local record = LiveOpsLogic.prune(current, now)
	for _, o in record.ops do
		if o.id == op.id then
			return record, nil -- already stored (a retried write)
		end
	end
	if #record.ops >= LiveOpsLogic.MAX_OPS then
		return nil, "too many ops: cancel or wait for old ones to end"
	end
	table.insert(record.ops, table.clone(op))
	record.rev += 1
	return record, nil
end

-- The record with op `id` cancelled (idempotent). nil and why when there is no such op.
function LiveOpsLogic.cancel(old: any, id: string, by: number, now: number): (Record?, string?)
	local record, issue = LiveOpsLogic.read(old)
	if issue then
		return nil, issue
	end
	record = LiveOpsLogic.prune(record, now)
	for _, op in record.ops do
		if op.id == id then
			if not op.cancelled then
				op.cancelled = now
				op.cancelledBy = by
				record.rev += 1
			end
			return record, nil
		end
	end
	return nil, "no such op"
end

-- Kill switch (Codex audit 2026-12-09 M2) -------------------------------------------------------------------

-- Whether boosts and due ops are held: while paused, and until the pause state was read once (`known`), so
-- a server whose config read failed never runs what the switch may be stopping.
function LiveOpsLogic.holds(paused: boolean, known: boolean): boolean
	return paused or not known
end

-- The wait after the `attempt`-th failed config read.
function LiveOpsLogic.configRetryDelay(attempt: number): number
	local list = LiveOpsLogic.CONFIG_RETRY
	return list[math.clamp(math.floor(attempt), 1, #list)]
end

-- Calls `get` (one guarded config read: ok, snapshot or error) until it succeeds, waiting configRetryDelay
-- between attempts; `onFail` hears each failure. Returns the snapshot. Yields only in `wait`.
function LiveOpsLogic.readUntil(
	get: () -> (boolean, any),
	wait: (seconds: number) -> (),
	onFail: ((attempt: number, err: any) -> ())?
): any
	local attempt = 0
	while true do
		attempt += 1
		local ok, value = get()
		if ok then
			return value
		end
		if onFail then
			onFail(attempt, value)
		end
		wait(LiveOpsLogic.configRetryDelay(attempt))
	end
end

-- A failed update can be the only notification of a pause. Retry until
-- a readable snapshot arrives, and let the caller hold effects meanwhile.
function LiveOpsLogic.readPause(read: () -> any, wait: (number) -> (), onFail: (number, any) -> ()): boolean
	return LiveOpsLogic.readUntil(function(): (boolean, any)
		local ok, value = pcall(read)
		if not ok then
			return false, value
		end
		if value ~= nil and type(value) ~= "boolean" then
			return false, "invalid liveops_paused value"
		end
		return true, value == true
	end, wait, onFail)
end

return LiveOpsLogic
