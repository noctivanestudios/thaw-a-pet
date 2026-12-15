--!strict
-- Kill switch rules (GAME_SPEC §4 Security "Containment: kill switches", spec rev 166; SAFE-05). Pure: the
-- record shape, the merge of the record with the experience config, scopes and expiries, write validation,
-- the fail rules and which income sources are withheld. Systems/KillSwitch runs them on every game server;
-- Data/KillStore writes the record from the admin place (tests/KillSwitch.spec).
--
-- Record (DataStore ThawPet_<channel>_LiveOps_v1 key `kill`, mirrored to the MemoryStore hash map
-- ThawPet_<channel>_Live key `kill`):
--   { v = 1, rev = <number, +1 per write>, sw = { [id] = { on, scope = "all" | JobId, by, reason, at, untilAt? } } }
-- Config (ConfigService JSON key `killswitch`, the owner on Creator Hub): { [id] = true } or { id, id, ... }.
--
-- Effective = config OR record: the config can only pause (a false or missing config value never clears a
-- record switch). A record switch applies on every server (scope "all") or on the server whose JobId it names,
-- until its untilAt. Unknown ids are ignored (an older server meeting a newer id; spec rev 168's `daily`).
--
-- Malformed state (Codex test review S5-M1) is not the same as an empty state. `parse` and `parseConfig` tell
-- them apart: a missing value (nil) is a valid empty state, a value that is present but unusable is unknown.
-- Systems/KillSwitch treats an unknown read like a failed one (the last known state stays; trade stays held
-- "starting" until a good read), and the writer refuses to build on an unreadable record.

local KillSwitches = require(script.Parent.Parent.Config.KillSwitches)

local KillLogic = {}

export type Entry = { on: boolean, scope: string, by: number, reason: string, at: number, untilAt: number? }
export type Record = { v: number, rev: number, sw: { [string]: Entry } }
export type Set = { [string]: boolean }
export type Change = { id: any, on: any, scope: any, untilAt: any, reason: any, by: any }

local function whole(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge and math.floor(n) == n
end

function KillLogic.empty(): Record
	return { v = KillSwitches.VERSION, rev = 0, sw = {} }
end

-- A JobId scope: letters, digits and dashes (a GUID), 8 to SCOPE_MAX characters.
function KillLogic.validScope(scope: any): boolean
	if scope == KillSwitches.SCOPE_ALL then
		return true
	end
	return type(scope) == "string"
		and #scope >= 8
		and #scope <= KillSwitches.SCOPE_MAX
		and string.match(scope, "^[%w%-]+$") ~= nil
end

-- One stored entry, or nil when a field that decides the switch (on, scope, untilAt) is unusable. The
-- descriptive fields (by, reason, at) fall back to neutral values.
local function readEntry(e: any): Entry?
	if type(e) ~= "table" or type(e.on) ~= "boolean" or not KillLogic.validScope(e.scope) then
		return nil
	end
	if e.untilAt ~= nil and not whole(e.untilAt) then
		return nil
	end
	return {
		on = e.on,
		scope = e.scope,
		by = if whole(e.by) then e.by else 0,
		reason = if type(e.reason) == "string" then string.sub(e.reason, 1, KillSwitches.REASON_MAX) else "",
		at = if whole(e.at) then e.at else 0,
		untilAt = if whole(e.untilAt) then e.untilAt else nil,
	}
end

-- A stored value as a record: (record) or (nil, why). nil (never written, or a mirror that expired) is the
-- valid empty record (rev 0); a value that is present but not a record is malformed: not a table, a rev that is
-- not a whole number >= 0, no `sw` table, or any entry with an id that is not a string of at most 40
-- characters, a non-boolean `on`, an invalid scope or a non-whole `untilAt`. Entries of ids this version does
-- not know are kept (a write from here must not erase a newer server's switch) but never apply.
function KillLogic.parse(value: any): (Record?, string?)
	local out = KillLogic.empty()
	if value == nil then
		return out, nil
	end
	if type(value) ~= "table" then
		return nil, `not a record ({type(value)})`
	end
	if not whole(value.rev) or value.rev < 0 then
		return nil, "rev"
	end
	if type(value.sw) ~= "table" then
		return nil, "sw"
	end
	-- Revision zero is reserved for the empty initial state. A nonempty tie
	-- with that state would otherwise drop a pause while opening the gate.
	if value.rev == 0 and next(value.sw) ~= nil then
		return nil, "rev"
	end
	out.rev = value.rev
	for id, e in value.sw do
		if type(id) ~= "string" or #id > 40 then
			return nil, "switch id"
		end
		local entry = readEntry(e)
		if not entry then
			return nil, `entry {id}`
		end
		out.sw[id] = entry
	end
	return out, nil
end

-- A stored value as a record for display only (the admin view): a malformed value shows as the empty record.
-- Decisions use `parse`.
function KillLogic.read(value: any): Record
	return (KillLogic.parse(value)) or KillLogic.empty()
end

-- The (JSON-decoded) config value as the set of ids it pauses: (set) or (nil, why). nil (the key is not set)
-- pauses nothing and is valid. The map form takes boolean values ({ "trade": true }: only `true` pauses), the
-- array form takes ids ({ "trade" }); anything else (a string that was not decoded, a number, a value of
-- another type in either form) is malformed. Ids this version does not know are kept and never apply.
function KillLogic.parseConfig(value: any): (Set?, string?)
	local out: Set = {}
	if value == nil then
		return out, nil
	end
	if type(value) ~= "table" then
		return nil, `not a table ({type(value)})`
	end
	for k, v in value do
		if type(k) == "string" and type(v) == "boolean" then
			if v then
				out[k] = true
			end
		elseif whole(k) and type(v) == "string" then
			out[v] = true
		else
			return nil, `entry {tostring(k)}`
		end
	end
	return out, nil
end

-- The config for display only (the admin view): a malformed value shows as nothing paused.
function KillLogic.readConfig(value: any): Set
	return (KillLogic.parseConfig(value)) or {}
end

-- The newer of two records (the higher rev; `a` on a tie).
function KillLogic.newer(a: Record, b: Record): Record
	return if b.rev > a.rev then b else a
end

-- Whether a record entry pauses its switch on the server `jobId` at `now`.
function KillLogic.entryOn(e: Entry, now: number, jobId: string): boolean
	if not e.on then
		return false
	end
	if e.scope ~= KillSwitches.SCOPE_ALL and e.scope ~= jobId then
		return false
	end
	return e.untilAt == nil or now < e.untilAt
end

-- The switches paused on this server: config OR record, known ids only.
function KillLogic.effective(record: Record, config: Set, now: number, jobId: string): Set
	local out: Set = {}
	for id, e in record.sw do
		if KillSwitches.byId[id] and KillLogic.entryOn(e, now, jobId) then
			out[id] = true
		end
	end
	for id, on in config do
		if on == true and KillSwitches.byId[id] then
			out[id] = true
		end
	end
	return out
end

-- A stable key of a set (sorted ids), to notice changes.
function KillLogic.key(set: Set): string
	local ids = {}
	for id in set do
		table.insert(ids, id)
	end
	table.sort(ids)
	return table.concat(ids, ",")
end

-- The refusal for a mechanic: "starting" while a fail-closed switch's state was never read on this server,
-- "paused" while it is on, nil otherwise. Fail-open switches never refuse before the first read; a silent
-- switch (rev 173 pet acts) never refuses at all.
function KillLogic.refusal(id: string, effective: Set, known: boolean): string?
	local s = KillSwitches.byId[id]
	if not s or s.silent then
		return nil
	end
	if s.failClosed and not known then
		return "starting"
	end
	if effective[id] then
		return "paused"
	end
	return nil
end

-- Whether Coins from a Wallet source type are withheld (fail-open: only an effective switch withholds;
-- CoinPack and any unlisted source never are).
function KillLogic.withholds(effective: Set, source: string): boolean
	if KillSwitches.NEVER[source] then
		return false
	end
	local id = KillSwitches.INCOME[source]
	return id ~= nil and effective[id] == true
end

-- Validates a change (a write by the admin place or a staff command). `needReason` false: the preview,
-- before the reason is typed. Returns (true) or (false, why).
function KillLogic.validate(change: Change, now: number, needReason: boolean?): (boolean, string?)
	if type(change) ~= "table" then
		return false, "change"
	end
	local id = change.id
	if type(id) ~= "string" then
		return false, "switch id"
	end
	if KillSwitches.NEVER[id] then
		return false, "Coin Packs and receipts are never paused"
	end
	if not KillSwitches.byId[id] then
		return false, "unknown switch"
	end
	if type(change.on) ~= "boolean" then
		return false, "on must be true or false"
	end
	if not KillLogic.validScope(change.scope) then
		return false, "scope: all or a server's JobId"
	end
	if change.untilAt ~= nil then
		if not change.on then
			return false, "an end time only goes with a pause"
		end
		if not whole(change.untilAt) or change.untilAt <= now then
			return false, "the end time is in the past"
		end
		if change.untilAt > now + KillSwitches.MAX_SECONDS then
			return false, "the end time is more than 30 days ahead"
		end
	end
	if needReason ~= false then
		local reason = change.reason
		if type(reason) ~= "string" or #reason < KillSwitches.REASON_MIN or #reason > KillSwitches.REASON_MAX then
			return false, "type a reason (5-200 characters)"
		end
		if not whole(change.by) or change.by == 0 then
			return false, "who"
		end
	end
	return true, nil
end

-- The record after a change, or (nil, why). The record's rev goes up by one; the switch's entry is replaced.
-- An unreadable stored record is never overwritten from here (its rev and its pauses are unknown: a fresh
-- record would clear them, and a lower rev would be ignored by every server that read the old one).
function KillLogic.apply(old: any, change: Change, now: number): (Record?, string?)
	local ok, why = KillLogic.validate(change, now, true)
	if not ok then
		return nil, why
	end
	local rec, bad = KillLogic.parse(old)
	if not rec then
		return nil, `the stored kill switch record is unreadable ({bad}): repair it with a rev at least as high`
	end
	local previous = rec.sw[change.id]
	if
		previous
		and change.scope ~= KillSwitches.SCOPE_ALL
		and change.scope ~= previous.scope
		and KillLogic.entryOn(previous, now, previous.scope)
	then
		return nil, "active switch has a different scope"
	end
	rec.rev += 1
	rec.sw[change.id] = {
		on = change.on,
		scope = change.scope,
		by = change.by,
		reason = change.reason,
		at = now,
		untilAt = change.untilAt,
	}
	return rec, nil
end

-- The admin view of a record and a config at `now` (each known switch: its record entry, whether the
-- config pauses it, whether it applies to every server now).
function KillLogic.view(record: Record, config: Set, now: number): { { [string]: any } }
	local out = {}
	for _, s in KillSwitches.LIST do
		local e = record.sw[s.id]
		table.insert(out, {
			id = s.id,
			kind = s.kind,
			label = s.label,
			failClosed = s.failClosed,
			entry = e,
			active = e ~= nil and e.on and (e.untilAt == nil or now < e.untilAt),
			config = config[s.id] == true,
		})
	end
	return out
end

return KillLogic
