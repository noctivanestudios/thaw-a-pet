--!strict
-- Kill switches on the game server (GAME_SPEC §4 Security "Containment: kill switches", spec rev 166, R49;
-- SAFE-05; Config/KillSwitches, Logic/KillLogic, Data/KillStore). RBAC-02 gathers this into the Admin Agent.
--
-- * State: effective = the experience config `killswitch` (owner, Creator Hub; can only pause) OR the record
--   (DataStore ThawPet_<channel>_LiveOps_v1 key `kill`, the newest rev seen) mirrored in the MemoryStore hash
--   map ThawPet_<channel>_Live key `kill`.
-- * Reads (one `step` a second): the mirror every MIRROR_POLL s, the record every RECORD_POLL + jitter s, both
--   PING_DELAY s after a `kill` ping on the channel's topic (Systems/LiveOps dispatches it), the config until
--   it loads (then ConfigSnapshot.UpdateAvailable). The 10 s target includes the scheduler and the mirror read.
-- * Fail rules: `trade` and `tradeVouchers` are fail-closed: refused "starting" until any kill state was read
--   once on this server (record, a stored mirror value, or the config). Everything else is fail-open. After a
--   read, a failed read keeps the last state. A switch with untilAt ends by itself (checked every step).
-- * Malformed state (Codex S5-M1): a value that is present but unusable (KillLogic.parse / parseConfig, or
--   config JSON that does not decode) is unknown, not empty: it counts as a failed read (the last known state
--   stays, nothing becomes known), never as a first read.
-- * A read that comes due while the same read is still running (a ping mid-read) runs again as soon as the
--   running one answers, so a ping is never lost behind a slow read.
-- * Effects: callers ask `refusal(id)` (nil, "paused" or "starting") for mechanics and `withholds(source)` for
--   Wallet sources; `onChanged` tells listeners (Systems/Trade closes open windows). A player whose Coins were
--   withheld is told once per pause state ("paused" Notify, UiText.paused).
-- * Pet acts (rev 173, kind "act": `flight`, `stun`; silent, fail-open): CAT-05 / CAT-06 ask `isOn(id)` before
--   a take-off or a stun tell starts and listen to `onChanged` to end a running stun at once; no refusal and
--   no toast. Before the first read `isOn` is false (the pets keep their acts).
-- Studio QA: `kill state | set id on|off [seconds] [jobId] | fail record|mirror|config|all n | restart | hold`.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local KillSwitches = require(ReplicatedStorage.Shared.Config.KillSwitches)
local KillLogic = require(ReplicatedStorage.Shared.Logic.KillLogic)
local StorePort = require(script.Parent.Parent.Data.StorePort)
local KillStore = require(script.Parent.Parent.Data.KillStore)

local KillSwitch = {}

export type Read = () -> (boolean, any)
export type Ports = { record: Read, mirror: Read, config: Read }
type Kind = string -- "record" | "mirror" | "config"

local rng = Random.new()

-- Engine seams (tests replace them; see tests/KillSwitch.spec).
KillSwitch.env = {
	now = function(): number
		return os.time()
	end,
	jobId = function(): string
		return game.JobId
	end,
	-- runs a read (it may yield); tests run it inline
	spawn = function(fn: () -> ())
		task.spawn(fn)
	end,
	random = function(lo: number, hi: number): number
		return rng:NextNumber(lo, hi)
	end,
	-- the withheld-income notice to one player
	notify = function(player: Player, payload: { [string]: any })
		local Net = require(ReplicatedStorage.Shared.Net) :: any
		Net.event("Notify"):FireClient(player, "paused", payload)
	end,
	log = function(line: string)
		print(line)
	end,
}

local ports: Ports? = nil
local record: KillLogic.Record = KillLogic.empty()
local config: KillLogic.Set = {}
local recordKnown = false
local configKnown = false
local configLoaded = false -- the config snapshot loaded: later changes arrive through `ingest("config")`
local effective: KillLogic.Set = {}
local effectiveKey = ""
local computedAt = -math.huge
local listeners: { (id: string, on: boolean) -> () } = {}
local nextAt: { [Kind]: number } = { record = 0, mirror = 0, config = 0 }
local configAttempts = 0
local pingAt: number? = nil
local inflight: { [Kind]: boolean } = {}
local reads: { [Kind]: number } = { record = 0, mirror = 0, config = 0 } -- successful reads
local failures: { [Kind]: number } = { record = 0, mirror = 0, config = 0 }
local malformed: { [Kind]: number } = { record = 0, mirror = 0, config = 0 } -- reads that answered garbage
local failNext: { [Kind]: number } = { record = 0, mirror = 0, config = 0 } -- Studio QA and tests
local told: { [Player]: string } = setmetatable({}, { __mode = "k" }) :: any
local held = false -- the live loop skips its steps (engine tests drive `step` themselves)
-- bumped by reset and setPorts: a read still running from before answers into nothing
local generation = 0

-- QA writes (Studio): the record port and mirror this server reads.
local writePort: StorePort.Port? = nil
local writeMirror: KillStore.Mirror? = nil

local function recompute()
	local now = KillSwitch.env.now()
	computedAt = now
	local nextEffective = KillLogic.effective(record, config, now, KillSwitch.env.jobId())
	local key = KillLogic.key(nextEffective)
	if key == effectiveKey then
		return
	end
	local before = effective
	effective = nextEffective
	effectiveKey = key
	for _, s in KillSwitches.LIST do
		local was, is = before[s.id] == true, nextEffective[s.id] == true
		if was ~= is then
			KillSwitch.env.log(
				`[KillSwitch] {s.id} {if is then "paused" else "resumed"} (record rev {record.rev}{if config[s.id]
					then ", config"
					else ""})`
			)
			for _, fn in listeners do
				local ok, err = pcall(function()
					fn(s.id, is)
				end)
				if not ok then
					warn(`[KillSwitch] listener for {s.id} failed: {err}`)
				end
			end
		end
	end
end

local function fresh()
	if KillSwitch.env.now() ~= computedAt then
		recompute()
	end
end

-- The config value as stored: (true, decoded) or (false, why). A JSON string that does not decode is
-- malformed, never "no config".
local function decodeConfig(value: any): (boolean, any)
	if type(value) ~= "string" then
		return true, value
	end
	local ok, decoded = pcall(function(): any
		return game:GetService("HttpService"):JSONDecode(value)
	end)
	-- A present JSON null is malformed. Only an absent key may clear the config.
	if not ok or decoded == nil then
		return false, "JSON"
	end
	return true, decoded
end

-- A read answered with a malformed value: a failed read (the last state stays, nothing becomes known).
local function unreadable(kind: Kind, why: string?): boolean
	failures[kind] += 1
	malformed[kind] += 1
	if malformed[kind] == 1 or malformed[kind] % 30 == 0 then
		warn(`[KillSwitch] {kind} value is malformed ({why or "?"}): kept the last state ({malformed[kind]} so far)`)
	end
	return false
end

-- One read result. `ok` false keeps the last state. A mirror read that finds no value (never written or
-- expired) is no state at all: it neither counts as the first read nor clears anything. A record that was
-- never written (nil) and a config without the key (nil) are valid empty states; a malformed value is not.
function KillSwitch.ingest(kind: Kind, ok: boolean, value: any): boolean
	if not ok then
		failures[kind] += 1
		return false
	end
	if kind == "config" then
		local decoded, raw = decodeConfig(value)
		if not decoded then
			return unreadable(kind, raw)
		end
		local set, why = KillLogic.parseConfig(raw)
		if not set then
			return unreadable(kind, why)
		end
		config = set
		configKnown = true
		configLoaded = true
	elseif kind == "mirror" and value == nil then
		return false
	else
		local read, why = KillLogic.parse(value)
		if not read then
			return unreadable(kind, why)
		end
		record = KillLogic.newer(record, read)
		recordKnown = true
	end
	reads[kind] += 1
	recompute()
	return true
end

local function retryDelay(attempt: number): number
	local list = KillSwitches.CONFIG_RETRY
	return list[math.clamp(attempt, 1, #list)]
end

local function runRead(kind: Kind)
	local p = ports
	if not p or inflight[kind] then
		return
	end
	inflight[kind] = true
	local gen = generation
	KillSwitch.env.spawn(function()
		local ok, value
		if failNext[kind] > 0 then
			failNext[kind] -= 1
			ok, value = false, "failing (QA)"
		else
			local called, rOk, rValue = pcall(p[kind])
			ok = called and rOk == true
			value = if called then rValue else rOk
		end
		if gen ~= generation then
			return -- reset or new ports while this read ran: its answer belongs to the old state
		end
		inflight[kind] = false
		if kind ~= "config" and not ok and failures[kind] % 6 == 0 then
			warn(`[KillSwitch] {kind} read failed ({failures[kind] + 1} so far): {value}`)
		end
		local accepted = KillSwitch.ingest(kind, ok, value)
		if kind == "config" and not accepted then
			configAttempts += 1
			nextAt.config = KillSwitch.env.now() + retryDelay(configAttempts)
			if not ok and (configAttempts == 1 or configAttempts % 10 == 0) then
				warn(`[KillSwitch] experience config unavailable (attempt {configAttempts}): {value}`)
			end
		end
	end)
end

-- One tick: expiries, then the reads that are due. Returns the reads started (tests).
function KillSwitch.step(): { string }
	local now = KillSwitch.env.now()
	recompute()
	local due: { Kind } = {}
	if pingAt and now >= pingAt then
		pingAt = nil
		nextAt.record = now
		nextAt.mirror = now
	end
	-- a read still running keeps its due time, so it runs again once the running one answers (a ping mid-read)
	if now >= nextAt.mirror and not inflight.mirror then
		nextAt.mirror = now + KillSwitches.MIRROR_POLL
		table.insert(due, "mirror")
	end
	if now >= nextAt.record and not inflight.record then
		nextAt.record = now + KillSwitches.RECORD_POLL + KillSwitch.env.random(0, KillSwitches.RECORD_JITTER)
		table.insert(due, "record")
	end
	if not configLoaded and now >= nextAt.config then
		nextAt.config = math.huge -- set again by the read's result
		table.insert(due, "config")
	end
	for _, kind in due do
		runRead(kind)
	end
	return due :: any
end

-- A `kill` ping (the channel's ops topic): read the record and the mirror after a short random delay.
function KillSwitch.onPing(_data: any)
	if pingAt == nil then
		pingAt = KillSwitch.env.now() + KillSwitch.env.random(KillSwitches.PING_DELAY_MIN, KillSwitches.PING_DELAY_MAX)
	end
end

-- Whether any kill state was read on this server (the fail-closed switches wait for it).
function KillSwitch.known(): boolean
	return recordKnown or configKnown
end

-- The refusal of a mechanic now: "starting" (fail-closed, never read), "paused", or nil. An unknown id is
-- a bug in the caller and raises (Guard turns it into an "error" refusal).
function KillSwitch.refusal(id: string): string?
	assert(KillSwitches.byId[id] ~= nil and KillSwitches.byId[id].kind == "mechanic", `unknown mechanic switch {id}`)
	fresh()
	return KillLogic.refusal(id, effective, KillSwitch.known())
end

-- Whether a switch is on now (any kind). The hook for the rev 173 pet acts (CAT-05 `flight`, CAT-06 `stun`):
-- silent and fail-open, so before the first read it is false. An unknown id is a bug in the caller and raises.
function KillSwitch.write(change: any, publish: KillStore.Publish): (boolean, string?)
	if not writePort or not writeMirror then
		return false, "unavailable"
	end
	local result = KillStore.write(writePort, writeMirror, publish, change, os.time())
	if not result.record then
		return false, result.why
	end
	record = KillLogic.newer(record, result.record)
	recompute()
	return true, result.note
end
function KillSwitch.isOn(id: string): boolean
	assert(KillSwitches.byId[id] ~= nil, `unknown kill switch {id}`)
	fresh()
	return effective[id] == true
end

-- Whether Coins from this Wallet source are withheld now (fail-open).
function KillSwitch.withholds(source: string): boolean
	fresh()
	return KillLogic.withholds(effective, source)
end

-- Tells a player once per pause state that some Coins were withheld.
function KillSwitch.tellWithheld(player: Player)
	if told[player] == effectiveKey then
		return
	end
	told[player] = effectiveKey
	KillSwitch.env.notify(player, { what = "income" })
end

-- `fn(id, on)` on every switch change on this server. Returns a function that removes it.
function KillSwitch.onChanged(fn: (id: string, on: boolean) -> ()): () -> ()
	table.insert(listeners, fn)
	return function()
		local i = table.find(listeners, fn)
		if i then
			table.remove(listeners, i)
		end
	end
end

function KillSwitch.effective(): KillLogic.Set
	fresh()
	return table.clone(effective)
end

-- The server heartbeat's field (Systems/LiveOps; the admin place's server list): rev, read yet, ids on.
function KillSwitch.heartbeat(): { [string]: any }
	fresh()
	return { r = record.rev, k = KillSwitch.known(), on = effectiveKey }
end

function KillSwitch.state(): { [string]: any }
	fresh()
	return {
		rev = record.rev,
		recordKnown = recordKnown,
		configKnown = configKnown,
		configLoaded = configLoaded,
		effective = effectiveKey,
		config = KillLogic.key(config),
		reads = table.clone(reads),
		failures = table.clone(failures),
		malformed = table.clone(malformed),
		jobId = KillSwitch.env.jobId(),
	}
end

-- Tests and Studio QA ------------------------------------------------------------------------------------

-- Forget everything read (a fresh server): nothing known, the reads due at the next step.
function KillSwitch.reset()
	record = KillLogic.empty()
	config = {}
	recordKnown = false
	configKnown = false
	configLoaded = false
	configAttempts = 0
	pingAt = nil
	nextAt = { record = 0, mirror = 0, config = 0 }
	reads = { record = 0, mirror = 0, config = 0 }
	failures = { record = 0, mirror = 0, config = 0 }
	malformed = { record = 0, mirror = 0, config = 0 }
	failNext = { record = 0, mirror = 0, config = 0 }
	generation += 1
	table.clear(inflight)
	table.clear(told)
	recompute()
end

function KillSwitch.setPorts(p: Ports?)
	ports = p
	generation += 1
	table.clear(inflight)
end

function KillSwitch.ports(): Ports?
	return ports
end

function KillSwitch.failNext(kind: Kind, n: number)
	failNext[kind] = math.max(0, math.floor(n))
end

-- The live loop skips its steps while held (engine tests step by hand).
function KillSwitch.hold(on: boolean)
	held = on
end

-- Live ports ------------------------------------------------------------------------------------------------

local function livePorts(): Ports
	local PlayerData = require(script.Parent.Parent.Data.PlayerData) :: any
	local names = PlayerData.NAMES
	local port: StorePort.Port = if PlayerData.USE_MOCK
		then StorePort.memory(names.liveOps)
		else StorePort.dataStore(names.liveOps)
	local setMirror: KillStore.Mirror
	local getMirror: KillStore.MirrorRead
	if PlayerData.USE_MOCK then
		setMirror, getMirror = KillStore.memoryMirror()
	else
		local MemoryStoreService = game:GetService("MemoryStoreService")
		local map: MemoryStoreHashMap? = nil
		local mapSet: KillStore.Mirror? = nil
		local mapGet: KillStore.MirrorRead? = nil
		local function open(): boolean
			if map then
				return true
			end
			local ok, m = pcall(function(): MemoryStoreHashMap
				return MemoryStoreService:GetHashMap(names.live)
			end)
			if ok then
				map = m
				mapSet, mapGet = KillStore.mirrorTo(m)
			end
			return ok
		end
		setMirror = function(rec: KillLogic.Record): (boolean, string?)
			if not open() or not mapSet then
				return false, "no hash map"
			end
			return (mapSet :: KillStore.Mirror)(rec)
		end
		getMirror = function(): (boolean, any)
			if not open() or not mapGet then
				return false, "no hash map"
			end
			return (mapGet :: KillStore.MirrorRead)()
		end
	end
	writePort = port
	writeMirror = setMirror
	local snapshot: ConfigSnapshot? = nil
	local mine: Ports
	local function readConfig(): (boolean, any)
		if not snapshot then
			local ok, s = pcall(function(): ConfigSnapshot
				return game:GetService("ConfigService"):GetConfigAsync()
			end)
			if not ok then
				return false, s
			end
			snapshot = s
			s.UpdateAvailable:Connect(function()
				local refreshed, value = pcall(function(): any
					s:Refresh()
					return s:GetValue(KillSwitches.CONFIG_KEY)
				end)
				if not refreshed then
					warn(`[KillSwitch] config refresh failed: {value}`)
				elseif ports == mine then -- engine tests may have swapped the ports
					KillSwitch.ingest("config", true, value)
				end
			end)
		end
		return true, (snapshot :: ConfigSnapshot):GetValue(KillSwitches.CONFIG_KEY)
	end
	mine = {
		record = function(): (boolean, any)
			return port.get(KillSwitches.KEY)
		end,
		mirror = getMirror,
		config = readConfig,
	}
	return mine
end

local function qa(cmd: any, a: any, b: any, c: any, d: any): any
	if cmd == "set" then
		local p, m = writePort, writeMirror
		if not p or not m then
			return "no store"
		end
		local seconds = if type(c) == "number" and c > 0 then math.floor(c) else nil
		local now = os.time()
		local result = KillStore.write(p, m, function(data: { [string]: any }): (boolean, string?)
			KillSwitch.onPing(data) -- this server only (Studio)
			return true, nil
		end, {
			id = a,
			on = b == "on" or b == true,
			scope = if type(d) == "string" and d ~= "" then d else KillSwitches.SCOPE_ALL,
			untilAt = if seconds and (b == "on" or b == true) then now + seconds else nil,
			reason = "Studio QA test",
			by = 1,
		}, now)
		return result.why or { rev = result.record and result.record.rev, note = result.note }
	elseif cmd == "fail" then
		local n = if type(b) == "number" then b else 1
		for _, kind in { "record", "mirror", "config" } do
			if a == kind or a == "all" then
				KillSwitch.failNext(kind, n)
			end
		end
		return true
	elseif cmd == "restart" then
		KillSwitch.reset()
		return true
	elseif cmd == "hold" then
		KillSwitch.hold(a == true or a == "on")
		return held
	end
	return KillSwitch.state()
end

function KillSwitch.start()
	if not ports then
		ports = livePorts()
	end
	task.spawn(function()
		while true do
			if not held then
				local ok, err = pcall(KillSwitch.step)
				if not ok then
					warn(`[KillSwitch] step failed: {err}`)
				end
			end
			task.wait(1)
		end
	end)
	local QA = require(script.Parent.QA) :: any
	QA.register(
		"kill",
		"kill ['state' | 'set' id 'on'|'off' seconds? jobId? | 'fail' 'record'|'mirror'|'config'|'all' n | 'restart' | 'hold' on]: kill switches on this server (Studio)",
		qa
	)
end

return KillSwitch
