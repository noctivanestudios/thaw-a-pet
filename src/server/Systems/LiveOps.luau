--!strict
-- Live operations on the game server (GAME_SPEC §4 LiveOps, spec rev 164, OPS-01..OPS-05; Logic/LiveOpsLogic).
--
-- * Source of truth: the live-ops record (DataStore `ThawPet_<channel>_LiveOps_v1`, key `ops`) that the admin
--   place edits. This server reads it at start and every POLL s (+ jitter, docs "Best practices for data
--   stores": stagger recurring requests), and again a moment after a MessagingService ping on the channel's
--   topic (best effort, docs "MessagingService": delivery is not guaranteed, so the poll stays).
-- * Boosts: the record's active boosts become modifier entries that Systems/Perks.get hands to every stat
--   read (Logic/StatLogic `live`), inside the stats' caps; a start or end re-syncs every player, whose HUD
--   shows a chip with a tip (Logic/ShopLogic.liveChips) and a start toast.
-- * Events and announcements: each due op runs once on each server it names, through the system's own start
--   path registered by the bootstrap (`registerEvent`), which keeps its own rules (one Core Ice at a time,
--   zone-gated announcements, rev 158). Announcement text was filtered for broadcast by the admin place.
-- * Kill switch: the experience config `liveops_paused` (ConfigService, editable on the Creator Hub without a
--   restart, docs "Experience configs") stops boosts and events while true. Until the config was read once
--   (a failed read is retried, LiveOpsLogic.CONFIG_RETRY) the server holds them too (Codex audit 2026-12-09 M2).
-- * Server list: a MemoryStore hash map entry per server (players, place, start, the last ops it ran),
--   refreshed every HEARTBEAT s with a short expiry, read by the admin console.

local ConfigService = game:GetService("ConfigService")
local MemoryStoreService = game:GetService("MemoryStoreService")
local MessagingService = game:GetService("MessagingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LiveOpsLogic = require(ReplicatedStorage.Shared.Logic.LiveOpsLogic)
local Net = require(ReplicatedStorage.Shared.Net)
local UiText = require(ReplicatedStorage.Shared.Config.UiText)
local ShopLogic = require(ReplicatedStorage.Shared.Logic.ShopLogic)
local PlayerData = require(script.Parent.Parent.Data.PlayerData)
local StorePort = require(script.Parent.Parent.Data.StorePort)
local Perks = require(script.Parent.Perks)
local Sync = require(script.Parent.Sync)
local EconomyGuard = require(script.Parent.EconomyGuard)
local KillSwitch = require(script.Parent.KillSwitch) -- spec rev 166 (SAFE-05): its state in the heartbeat

local LiveOps = {}

LiveOps.POLL = 35 -- allow a one-minute boost to reach servers even if the ping was lost
LiveOps.POLL_JITTER = LiveOpsLogic.POLL_MAX - LiveOps.POLL
LiveOps.PING_DELAY = 3 -- s of random delay before re-reading after a ping (servers do not read at once)
LiveOps.HEARTBEAT = 30
LiveOps.HEARTBEAT_TTL = 90
LiveOps.RESULTS = 6 -- recent op results in the heartbeat

export type EventFn = (args: { [string]: any }, op: LiveOpsLogic.Op) -> (boolean, string?)
export type MessageFn = (data: { [string]: any }) -> ()

local record: LiveOpsLogic.Record = LiveOpsLogic.empty()
local applied: { [string]: boolean } = {}
local events: { [string]: EventFn } = {}
local listeners: { [string]: { MessageFn } } = {}
local active: { [string]: LiveOpsLogic.Active } = {}
local activeKey = ""
local modifiers: { any } = {}
local paused = false
local pauseKnown = false -- the config was read once (until then boosts and ops are held, M2)
local results: { { id: string, ok: boolean, why: string? } } = {}
local port: StorePort.Port? = nil
local startedAt = os.time()
local rng = Random.new()
local readQueued = false

LiveOps.env = {
	now = os.time,
	jobId = function(): string
		return game.JobId
	end,
}

local function storePort(): StorePort.Port
	if not port then
		port = if PlayerData.USE_MOCK
			then StorePort.memory(PlayerData.NAMES.liveOps)
			else StorePort.dataStore(PlayerData.NAMES.liveOps)
	end
	return port :: StorePort.Port
end

-- Tests and Studio QA: a memory port (nil: the channel's store).
function LiveOps.setPort(p: StorePort.Port?)
	port = p
end

-- The bootstrap registers each event's start path (Logic/LiveOpsLogic.EVENTS ids).
function LiveOps.registerEvent(id: string, fn: EventFn)
	events[id] = fn
end

-- Other systems listen to messages of a type on the channel's topic (Systems/Bans: "ban", "kick", "unban").
function LiveOps.onMessage(kind: string, fn: MessageFn)
	local list = listeners[kind]
	if not list then
		list = {}
		listeners[kind] = list
	end
	table.insert(list, fn)
end

function LiveOps.record(): LiveOpsLogic.Record
	return record
end

function LiveOps.active(): { [string]: LiveOpsLogic.Active }
	return active
end

function LiveOps.paused(): boolean
	return paused
end

-- Boosts and due ops held: paused, or the pause state not read yet (M2).
function LiveOps.held(): boolean
	return LiveOpsLogic.holds(paused, pauseKnown)
end

-- The live modifier entries for Perks.get (the same for every player on this server).
function LiveOps.modifiers(): { any }?
	return if #modifiers > 0 then modifiers else nil
end

local function note(id: string, ok: boolean, why: string?)
	table.insert(results, { id = id, ok = ok, why = why })
	while #results > LiveOps.RESULTS do
		table.remove(results, 1)
	end
end

local function toastAll(text: string)
	Net.event("Notify"):FireAllClients("liveOps", { text = text })
end

local function boostLine(a: LiveOpsLogic.Active): string
	local tip = UiText.liveOps.line[a.kind] or a.kind
	return string.format(tip, ShopLogic.multText(a.mult))
end

-- Recomputes the active boosts; a change re-syncs every player and toasts the boosts that started.
local function refreshBoosts()
	local now = LiveOps.env.now()
	local nextActive = if LiveOps.held() then {} else LiveOpsLogic.activeBoosts(record, now, LiveOps.env.jobId())
	local parts = {}
	for _, kind in LiveOpsLogic.BOOST_ORDER do
		local a = nextActive[kind]
		if a then
			table.insert(parts, `{kind}={a.mult}@{a.endsAt}#{a.id}`)
		end
	end
	local key = table.concat(parts, "|")
	if key == activeKey then
		return
	end
	local before = active
	active = nextActive
	activeKey = key
	modifiers = LiveOpsLogic.modifiers(active)
	for kind, a in active do
		local was = before[kind]
		if was == nil or was.id ~= a.id then
			toastAll(string.format(UiText.liveOps.started, boostLine(a)))
		end
	end
	Perks.liveChanged()
	Sync.markAllDirty()
end

-- Runs the event and announcement ops due on this server (each once).
local function runDue()
	if LiveOps.held() then
		return
	end
	for _, op in LiveOpsLogic.due(record, LiveOps.env.now(), applied, LiveOps.env.jobId()) do
		applied[op.id] = true
		if op.kind == "announce" and type(op.text) == "string" then
			toastAll(op.text)
			note(op.id, true, nil)
		elseif op.kind == "event" and type(op.event) == "string" then
			local fn = events[op.event]
			if not fn then
				note(op.id, false, "no start path")
				warn(`[LiveOps] event {op.event} has no start path`)
			else
				local ok, done, why = pcall(fn, op.args or {}, op)
				if not ok then
					note(op.id, false, tostring(done))
					warn(`[LiveOps] event {op.event} ({op.id}) failed: {done}`)
				else
					note(op.id, done == true, why)
					print(`[LiveOps] event {op.event} ({op.id}) by {op.by}: {if done then "started" else why}`)
				end
			end
		end
	end
end

-- Reads the record now. False when the read failed (the last record stays in force).
function LiveOps.reconcile(): boolean
	local ok, value = storePort().get(LiveOpsLogic.KEY)
	if not ok then
		return false
	end
	local nextRecord, issue = LiveOpsLogic.reconcile(record, value)
	if issue then
		warn(`[LiveOps] {issue}`)
	end
	record = nextRecord
	refreshBoosts()
	runDue()
	return issue == nil
end

-- Tests: use this record directly (no store).
function LiveOps.setRecordForTests(r: LiveOpsLogic.Record)
	record = r
	refreshBoosts()
end

-- Tests: run one tick (boost changes and due ops).
function LiveOps.step()
	refreshBoosts()
	runDue()
end

local function queueRead()
	if readQueued then
		return
	end
	readQueued = true
	task.delay(rng:NextNumber(0.5, LiveOps.PING_DELAY), function()
		readQueued = false
		LiveOps.reconcile()
	end)
end

local function onTopic(message: any)
	local data = if type(message) == "table" then message.Data else nil
	if type(data) ~= "table" or type(data.t) ~= "string" then
		return
	end
	if data.t == "ops" then
		queueRead()
		return
	end
	local list: { MessageFn } = listeners[data.t] or {}
	for _, fn in list do
		task.spawn(fn, data)
	end
end

-- Transient offer counts for staff inspection only. Never approve a debit
-- from this sample. AdminInbox checks the current server escrow at apply.
local function offers(): any
	local inventory = require(script.Parent.Vouchers)
	local definitions = require(ReplicatedStorage.Shared.Config.Vouchers)
	local out: any = {}
	for _, player in Players:GetPlayers() do
		if PlayerData.get(player) then
			local stacks: any = {}
			for _, def in definitions.list do
				local n = inventory.offered(player, def.key)
				if n > 0 then
					stacks[def.key] = n
				end
			end
			out[tostring(player.UserId)] = stacks
		end
	end
	return out
end
local function heartbeat(map: MemoryStoreHashMap?)
	if not map then
		return
	end
	local value = {
		p = #Players:GetPlayers(),
		offers = offers(),
		max = Players.MaxPlayers,
		pl = game.PlaceId,
		st = startedAt,
		at = os.time(),
		v = game.PlaceVersion,
		ops = results,
		paused = paused,
		held = LiveOps.held(), -- paused, or the kill switch not read yet (M2)
		economy = EconomyGuard.heartbeat(os.time()),
		kill = KillSwitch.heartbeat(), -- SAFE-05: record rev, read yet, the switches on here
	}
	local ok, err = pcall(function()
		map:SetAsync(game.JobId, value, LiveOps.HEARTBEAT_TTL)
	end)
	if not ok then
		warn(`[LiveOps] heartbeat failed: {err}`)
	end
end

local function watchConfig()
	-- retried until it works (M2); boosts and ops are held meanwhile (LiveOps.held)
	local snapshot: ConfigSnapshot = LiveOpsLogic.readUntil(
		function(): (boolean, any)
			return pcall(function(): ConfigSnapshot
				return ConfigService:GetConfigAsync()
			end)
		end,
		task.wait,
		function(attempt: number, err: any)
			if attempt == 1 or attempt % 10 == 0 then
				warn(`[LiveOps] experience config unavailable (attempt {attempt}): {err}; live ops held until it reads`)
			end
		end
	)
	local reading, pending = false, false
	local function read(refresh: boolean)
		if reading then
			pending = true
			return
		end
		reading = true
		repeat
			pending = false
			local nextPaused = LiveOpsLogic.readPause(
				function()
					if refresh then
						snapshot:Refresh()
					end
					return snapshot:GetValue("liveops_paused")
				end,
				task.wait,
				function(attempt, err)
					pauseKnown = false
					refresh = true
					refreshBoosts()
					if attempt == 1 or attempt % 10 == 0 then
						warn(`[LiveOps] pause read failed (attempt {attempt}): {err}; live ops held`)
					end
				end
			)
			refresh = true
			if not pending then
				paused, pauseKnown = nextPaused, true
				refreshBoosts()
			end
		until not pending
		reading = false
	end
	snapshot.UpdateAvailable:Connect(function()
		read(true)
	end)
	read(false)
end

function LiveOps.start()
	Perks.setLiveProvider(LiveOps.modifiers)
	Sync.addProvider(function(_player: Player, state: { [string]: any })
		local list = {}
		for _, kind in LiveOpsLogic.BOOST_ORDER do
			local a = active[kind]
			if a then
				table.insert(list, { k = kind, m = a.mult, u = a.endsAt, n = a.name })
			end
		end
		state.liveBoosts = list
	end)
	task.spawn(watchConfig)
	task.spawn(function()
		local ok, err = pcall(function()
			MessagingService:SubscribeAsync(PlayerData.NAMES.topic, onTopic)
		end)
		if not ok then
			warn(`[LiveOps] topic subscription failed (polling only): {err}`)
		end
	end)
	task.spawn(function()
		LiveOps.reconcile()
		while true do
			local waitFor = LiveOps.POLL + rng:NextNumber(0, LiveOps.POLL_JITTER)
			local deadline = os.clock() + waitFor
			while os.clock() < deadline do
				task.wait(1)
				local ok, err = pcall(function(): any
					LiveOps.step()
					return nil
				end)
				if not ok then
					warn(`[LiveOps] step failed: {err}`)
				end
			end
			LiveOps.reconcile()
		end
	end)
	-- the server list is keyed by JobId, which is empty in Studio: no heartbeat there (it only logged errors)
	if not PlayerData.USE_MOCK and game.JobId ~= "" then
		task.spawn(function()
			local hashMap: MemoryStoreHashMap? = nil
			local delay = rng:NextNumber(0, 10)
			while true do
				if not hashMap then
					local ok, map = pcall(function(): MemoryStoreHashMap
						return MemoryStoreService:GetHashMap(PlayerData.NAMES.servers)
					end)
					if ok then
						hashMap = map
					else
						warn(`[LiveOps] server list unavailable, retrying next heartbeat: {map}`)
					end
				end
				task.wait(delay)
				heartbeat(hashMap)
				delay = LiveOps.HEARTBEAT
			end
		end)
		game:BindToClose(function()
			pcall(function()
				MemoryStoreService:GetHashMap(PlayerData.NAMES.servers):RemoveAsync(game.JobId)
			end)
		end)
	end
	local QA = require(script.Parent.QA) :: any
	QA.register(
		"liveops",
		"liveops ['read' | 'state' | 'boost' kind mult seconds | 'event' id | 'clear']: live-ops record, or a test op in this server's store (Studio)",
		function(cmd: any, a: any, b: any, c: any): any
			local now = os.time()
			if cmd == "read" then
				return LiveOps.reconcile()
			elseif cmd == "boost" or cmd == "event" then
				local op: any = {
					id = `qa{now}{rng:NextInteger(100, 999)}`,
					kind = cmd,
					by = 1,
					reason = "Studio QA test",
					created = now,
					start = now,
					seconds = if type(c) == "number" then c else 120,
					boost = if cmd == "boost" then a else nil,
					mult = if cmd == "boost" then b else nil,
					event = if cmd == "event" then a else nil,
					args = if cmd == "event" and type(b) == "table" then b else {},
					override = true,
				}
				local why = nil
				local wrote = storePort().update(LiveOpsLogic.KEY, function(old: any): any
					local nextRecord, reason = LiveOpsLogic.add(old, op, now)
					why = reason
					return nextRecord
				end)
				if not wrote or why then
					return why or "write failed"
				end
				LiveOps.reconcile()
				return op.id
			elseif cmd == "clear" then
				local wrote = storePort().update(LiveOpsLogic.KEY, function(old: any): any
					local cleared = LiveOpsLogic.empty()
					cleared.rev = LiveOpsLogic.read(old).rev + 1
					return cleared
				end)
				return wrote and LiveOps.reconcile()
			end
			return {
				rev = record.rev,
				ops = #record.ops,
				active = active,
				paused = paused,
				held = LiveOps.held(),
				results = results,
			}
		end
	)
end

return LiveOps
