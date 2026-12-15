--!strict
-- The per-player event journal on the game server (GAME_SPEC §5 Journal, spec rev 164, ANL-01, ANL-02).
--
-- * `Journal.log(player, kind, data)` is the generic API (Data/JournalLogic kinds; a later feature registers
--   its own with JournalLogic.register). Events wait in a per-player buffer in memory.
-- * Coins changes (Systems/Wallet) are summed per minute (JournalLogic.addCoins): one `coins` event per
--   window instead of one per catch or income tick.
-- * Flushes: a buffer flushes once it holds FLUSH_EVENTS, or FLUSH_SECONDS (+ a per-player jitter) after
--   the last flush, only while the server keeps RESERVE standard read and write requests for gameplay saves
--   (DataStoreService:GetRequestBudgetForRequestType); a deferred buffer keeps at most BUFFER_MAX events (the
--   oldest Coins windows go first, counted in a `gap` event). The last flush runs when the player leaves
--   and at shutdown (BindToClose, before ProfileStore's own close), with only one request of budget needed.
-- * Trade index: the server that decides a trade writes the trade id into both players' indexes (present
--   or not); a load that settles a pending trade writes it again (idempotent).
-- Studio on ProfileStore.Mock keeps the journal in memory (`journal` QA command reads it).

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local PlayerData = require(script.Parent.Parent.Data.PlayerData)
local HttpService = game:GetService("HttpService")
local EconomyGuard = require(script.Parent.EconomyGuard)
local EconomyDays = require(script.Parent.Parent.Data.EconomyDays)
local JournalLogic = require(script.Parent.Parent.Data.JournalLogic)
local JournalStore = require(script.Parent.Parent.Data.JournalStore)
local StorePort = require(script.Parent.Parent.Data.StorePort)

local Journal = {}

type Event = JournalLogic.Event

type State = {
	userId: number,
	player: Player?,
	pn: number?, -- current page (nil until the head was read)
	buffer: { Event },
	agg: JournalLogic.Agg?,
	days: { any },
	retry: { id: string, rows: { any } }?,
	dayFlush: number,
	dayBusy: boolean,
	balance: number?,
	earned: number?,
	last: number, -- os.clock() of the last flush
	jitter: number,
	flushing: boolean,
	lost: number, -- events dropped since the last stored gap event
	joinedAt: number,
	gone: boolean, -- the player left (the state is dropped after its final flush)
	pending: { id: string, chunks: { { Event } }, index: number }?,
}

local states: { [number]: State } = {}
local rng = Random.new()
local port: StorePort.Port? = nil
local pendingIndex: { { userId: number, entry: JournalLogic.IndexEntry, tries: number } } = {}

-- Tests and Studio QA replace these.
Journal.env = {
	now = os.time,
	clock = os.clock,
	-- (read, write) standard request budgets left on this server
	budget = function(): (number, number)
		local ok, r, w = pcall(function(): (number, number)
			return DataStoreService:GetRequestBudgetForRequestType(Enum.DataStoreRequestType.StandardRead),
				DataStoreService:GetRequestBudgetForRequestType(Enum.DataStoreRequestType.StandardWrite)
		end)
		if not ok then
			return 0, 0
		end
		return r, w
	end,
}

function Journal.port(): StorePort.Port
	if not port then
		port = if PlayerData.USE_MOCK
			then StorePort.memory(PlayerData.NAMES.journal)
			else StorePort.dataStore(PlayerData.NAMES.journal)
	end
	return port :: StorePort.Port
end

-- Tests: a memory port (nil: back to the channel's store on next use).
function Journal.setPort(p: StorePort.Port?)
	port = p
end

local function stateOf(userId: number): State
	local s = states[userId]
	if not s then
		s = {
			userId = userId,
			pn = nil,
			buffer = {},
			agg = nil,
			days = {},
			dayFlush = Journal.env.now(),
			dayBusy = false,
			last = Journal.env.clock(),
			jitter = rng:NextNumber(0, JournalLogic.FLUSH_JITTER),
			flushing = false,
			lost = 0,
			joinedAt = Journal.env.now(),
			gone = false,
			pending = nil,
		}
		states[userId] = s
	end
	return s
end

local function push(s: State, ev: Event)
	s.lost += JournalLogic.push(s.buffer, ev)
end

-- Logs an event for a user (generic API). False when the kind is unknown or the data unusable.
function Journal.logUser(userId: number, kind: string, data: { [string]: any }?): boolean
	if type(userId) ~= "number" or userId ~= userId then
		return false
	end
	local ev = JournalLogic.event(Journal.env.now(), kind, data)
	if not ev then
		if RunService:IsStudio() then
			warn(`[Journal] refused event kind {tostring(kind)}`)
		end
		return false
	end
	push(stateOf(userId), ev)
	return true
end

function Journal.log(player: Player, kind: string, data: { [string]: any }?): boolean
	if kind == "petIn" or kind == "petOut" then
		EconomyGuard.pet(player, kind, data)
	end
	return Journal.logUser(player.UserId, kind, data)
end

-- A Coins change (Systems/Wallet): summed into the player's current one-minute window.
local dayStore: StorePort.Port? = nil
local function flushDays(s: State, final: boolean): boolean
	if s.dayBusy then
		return false
	end
	if not s.retry and #s.days == 0 then
		return true
	end
	if not final then
		if Journal.env.now() < s.dayFlush + 3600 then
			return true
		end
		local r, w = Journal.env.budget()
		if not JournalLogic.budgetOk(r, w, false) then
			return false
		end
	end
	if not dayStore then
		dayStore = if PlayerData.USE_MOCK
			then StorePort.memory(PlayerData.NAMES.security)
			else StorePort.dataStore(PlayerData.NAMES.security)
	end
	if not s.retry then
		s.retry = { id = HttpService:GenerateGUID(false), rows = s.days }
		s.days = {}
	end
	local batch = assert(s.retry, "missing daily batch")
	s.dayBusy = true
	local ran, stored = pcall((dayStore :: StorePort.Port).update, EconomyDays.key(s.userId), function(old: any)
		return EconomyDays.encode(EconomyDays.merge(EconomyDays.decode(old), s.userId, batch.id, batch.rows))
	end, s.userId)
	s.dayBusy = false
	if not ran or not stored then
		s.dayFlush = Journal.env.now() - 3540
		warn(`[Journal] daily ledger delayed for {s.userId}`)
		return false
	end
	s.retry = nil
	s.dayFlush = Journal.env.now()
	return #s.days == 0
end

local function recordWindow(s: State, event: Event)
	EconomyDays.add(s.days, event)
	push(s, event)
	if s.player then
		EconomyGuard.window(s.player, event)
	end
end

function Journal.coins(
	player: Player,
	flow: string,
	amount: number,
	kind: string,
	sku: string,
	balance: number,
	ref: string?
)
	local s = stateOf(player.UserId)
	local agg, closed, big = JournalLogic.addCoins(s.agg, Journal.env.now(), flow, amount, kind, sku, balance, ref)
	if closed then
		recordWindow(s, closed)
	end
	if flow == "source" and amount > 0 then
		EconomyGuard.credit(player, agg.last, kind, sku, amount, ref)
	end
	if agg ~= s.agg and s.balance then
		agg.b0 = s.balance
	end
	local profile = PlayerData.get(player)
	local earned = profile and profile.stats and profile.stats.coinsEarned
	if type(earned) == "number" then
		if s.earned and earned < s.earned then
			agg.counterDrop = true
		end
		s.earned = earned
	end
	s.balance, s.agg = balance, agg
	if big then
		push(s, big)
	end
end

local function closeWindow(s: State)
	if s.agg then
		recordWindow(s, JournalLogic.closeCoins(s.agg))
		s.agg = nil
	end
end

-- Also check an idle wallet. A balance edited after the last transaction must
-- reconcile before leaving, even if no further Wallet call ever arrives.
local function sample(s: State, player: Player, profile: any, now: number, leaving: boolean)
	local earned = profile.stats and profile.stats.coinsEarned
	local decreased = type(earned) == "number" and s.earned ~= nil and earned < s.earned
	if (s.balance and profile.coins ~= s.balance) or decreased then
		local agg: JournalLogic.Agg = s.agg or JournalLogic.addCoins(nil, now, "held", 0, "Income", "", profile.coins)
		if not s.agg then
			agg.b0 = s.balance or profile.coins
			s.agg = agg
		end
		agg.bal = profile.coins
		if decreased then
			agg.counterDrop = true
		end
		s.balance, s.earned = profile.coins, earned
	end
	if leaving or (s.agg and now - s.agg.t0 >= JournalLogic.COIN_WINDOW) then
		closeWindow(s)
	end
	EconomyGuard.poll(player, now, leaving)
end

-- Pets (registered by the bootstrap: Pets.onGranted / Pets.onLost) ------------------------------------------

function Journal.petIn(player: Player, record: any, _isNew: boolean?)
	if type(record) ~= "table" then
		return
	end
	Journal.log(player, "petIn", {
		id = record.id,
		sp = record.sp,
		va = record.va,
		sz = record.sz,
		st = record.stars,
		sk = record.sk,
		src = record.src,
		zn = record.zn,
	})
end

function Journal.petOut(player: Player, record: any, how: string, tradeId: string?)
	if type(record) ~= "table" then
		return
	end
	Journal.log(player, "petOut", JournalLogic.petOut(record, how, tradeId))
end

-- Flushing ------------------------------------------------------------------------------------------------

-- Writes the user's buffer now (one flush at a time per user). `final`: the player left or the server
-- closes (the budget needs one request, the Coins window closes). Returns true when the buffer is empty after.
function Journal.flush(userId: number, final: boolean?): boolean
	local s = states[userId]
	if not s then
		return true
	end
	local daysOk = true
	if final then
		closeWindow(s)
		daysOk = flushDays(s, true)
	end
	if s.flushing then
		return false
	end
	if s.lost > 0 then
		local gap = JournalLogic.event(Journal.env.now(), "gap", { n = s.lost })
		if gap then
			table.insert(s.buffer, gap)
		end
		s.lost = 0
	end
	if not s.pending and #s.buffer == 0 then
		return daysOk
	end
	local r, w = Journal.env.budget()
	if not JournalLogic.budgetOk(r, w, final == true) then
		return false
	end
	s.flushing = true
	local p = Journal.port()
	local ok, result = pcall(function(): boolean
		if s.pn == nil then
			local pn = JournalStore.readPn(p, userId)
			if pn == nil then
				return false
			end
			s.pn = pn
		end
		-- Detach immutable chunks. Retrying an ambiguous write must send the same
		-- chunk with the same id, even if more events arrived or the player rejoined.
		if not s.pending then
			s.pending = { id = HttpService:GenerateGUID(false), chunks = JournalLogic.split(s.buffer), index = 1 }
			s.buffer = {}
		end
		local batch = assert(s.pending, "missing journal batch")
		while batch.index <= #batch.chunks do
			local stored, pn =
				JournalStore.append(p, userId, s.pn :: number, batch.chunks[batch.index], `{batch.id}.{batch.index}`)
			s.pn = pn
			if not stored then
				return false
			end
			batch.index += 1
		end
		s.pending = nil
		return true
	end)
	s.flushing = false
	s.last = Journal.env.clock()
	if not ok then
		warn(`[Journal] flush {userId} failed: {result}`)
		return false
	end
	return daysOk and result and #s.buffer == 0
end

-- Trade index: both players of a decided trade (present or not), retried from the tick on failure.
function Journal.indexTrade(userIds: { number }, id: string, at: number, state: string)
	if #userIds == 2 then
		for i, u in userIds do
			local other = userIds[if i == 1 then 2 else 1]
			table.insert(pendingIndex, { userId = u, entry = { id = id, at = at, w = other, s = state }, tries = 0 })
		end
	elseif #userIds == 1 then
		table.insert(pendingIndex, { userId = userIds[1], entry = { id = id, at = at, w = 0, s = state }, tries = 0 })
	end
end

-- Before a trade's decision (TradeJournal env.index; Codex audit 2026-12-09 M1): the trade id goes into both
-- players' indexes now, state "open", so every ledger that can hold their UserIds is listed in each
-- player's index (the erasure step reads it). Yields; true only when both writes succeeded (the commit
-- aborts otherwise). The decided state follows through `indexTrade` (same id: updated in place).
function Journal.indexOpen(userIds: { number }, id: string, at: number): boolean
	local all = true
	for i, u in userIds do
		local other = userIds[if i == 1 then 2 else 1] or 0
		local ok = JournalStore.indexTrade(Journal.port(), u, { id = id, at = at, w = other, s = "open" })
		all = all and ok
	end
	return all
end

-- Settled from a load (Trade.settle): the partner is in the ledger, the index entry for this side.
function Journal.indexOne(userId: number, id: string, at: number, partner: number, state: string)
	table.insert(pendingIndex, { userId = userId, entry = { id = id, at = at, w = partner, s = state }, tries = 0 })
end

local INDEX_TRIES = 5

local function drainIndex(final: boolean)
	if #pendingIndex == 0 then
		return
	end
	local list = pendingIndex
	pendingIndex = {}
	for _, item in list do
		local r, w = Journal.env.budget()
		if not JournalLogic.budgetOk(r, w, final) then
			table.insert(pendingIndex, item)
			continue
		end
		local ok = JournalStore.indexTrade(Journal.port(), item.userId, item.entry)
		if not ok then
			item.tries += 1
			if item.tries < INDEX_TRIES then
				table.insert(pendingIndex, item)
			else
				warn(`[Journal] trade index of {item.userId} missed trade {item.entry.id} (ledger keeps it)`)
			end
		end
	end
end

-- One pass of the flush loop (tests call it with their own clock).
function Journal.tick()
	local now = Journal.env.now()
	for userId, s in states do
		-- a window that ended is closed even without a new change
		local player = s.player
		local profile = if player then PlayerData.get(player) else nil
		if player and profile then
			sample(s, player, profile, now, false)
		elseif s.agg and now - s.agg.t0 >= JournalLogic.COIN_WINDOW then
			closeWindow(s)
		end
		if not s.gone and not s.dayBusy and now >= s.dayFlush + 3600 and (s.retry or #s.days > 0) then
			task.spawn(flushDays, s, false)
		end
		if s.gone then
			if not s.flushing and not s.dayBusy then
				task.spawn(function()
					if Journal.flush(userId, true) and states[userId] == s and s.gone then
						states[userId] = nil
					end
				end)
			end
		elseif
			not s.flushing
			and JournalLogic.due(#s.buffer + (if s.pending then 1 else 0), s.last, Journal.env.clock(), s.jitter)
		then
			task.spawn(Journal.flush, userId, false)
		end
	end
	task.spawn(drainIndex, false)
end

-- The buffered events of a user (QA, tests).
function Journal.buffered(userId: number): { Event }
	local s = states[userId]
	return if s then table.clone(s.buffer) else {}
end

-- The open Coins window of a user as its event would read (QA, tests; SAFE-05 withheld Coins), or nil.
function Journal.coinWindow(userId: number): Event?
	local s = states[userId]
	return if s and s.agg then JournalLogic.closeCoins(s.agg) else nil
end

-- Session events ------------------------------------------------------------------------------------------

local function count(t: any): number
	local n = 0
	if type(t) == "table" then
		for _ in t do
			n += 1
		end
	end
	return n
end

function Journal.start()
	PlayerData.onLoaded(function(player: Player, profile: any)
		local s = stateOf(player.UserId)
		s.gone = false
		s.player = player
		EconomyGuard.join(player, profile, Journal.env.now())
		s.joinedAt = Journal.env.now()
		s.balance = profile.coins
		s.earned = profile.stats and profile.stats.coinsEarned
		Journal.log(player, "join", {
			job = string.sub(game.JobId, 1, 40),
			place = game.PlaceId,
			ch = PlayerData.CHANNEL,
			coins = profile.coins,
			pets = count(profile.pets),
			heater = profile.heater,
			ver = profile.version,
		})
	end)
	PlayerData.onReleasing(function(player: Player, profile: any)
		local s = states[player.UserId]
		if not s then
			return
		end
		sample(s, player, profile, Journal.env.now(), true)
		s.player = nil
		Journal.log(player, "leave", {
			secs = Journal.env.now() - s.joinedAt,
			coins = profile.coins,
			pets = count(profile.pets),
			heater = profile.heater,
		})
		s.gone = true
		task.spawn(function()
			if Journal.flush(player.UserId, true) and states[player.UserId] == s and s.gone then
				states[player.UserId] = nil
			end
		end)
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		-- a session that never loaded (failed load) still flushes what it logged (a settled trade)
		local s = states[player.UserId]
		if s then
			s.gone = true
		end
	end)
	task.spawn(function()
		while true do
			task.wait(5)
			local ok, err = pcall(function(): any
				Journal.tick()
				return nil
			end)
			if not ok then
				warn(`[Journal] tick failed: {err}`)
			end
		end
	end)
	game:BindToClose(function()
		local deadline = os.clock() + 20
		for userId, s in states do
			closeWindow(s)
			task.spawn(Journal.flush, userId, true)
		end
		task.spawn(drainIndex, true)
		while os.clock() < deadline do
			local busy = #pendingIndex > 0
			for _, s in states do
				if s.flushing or s.pending or #s.buffer > 0 or s.dayBusy or s.retry or #s.days > 0 then
					busy = true
					break
				end
			end
			if not busy then
				break
			end
			task.wait(0.25)
			for userId, s in states do
				if not s.flushing and not s.dayBusy and (s.pending or #s.buffer > 0 or s.retry or #s.days > 0) then
					task.spawn(Journal.flush, userId, true)
				end
			end
		end
	end)
	local QA = require(script.Parent.QA) :: any
	QA.register(
		"journal",
		"journal [userId] [n]: the last n journal events of a user (stored and buffered; Studio)",
		function(userId: any, n: any): any
			local u = if type(userId) == "number" then userId else (Players:GetPlayers()[1] or {}).UserId
			if type(u) ~= "number" then
				return "no player"
			end
			local p = Journal.port()
			local okHead, head = JournalStore.readHead(p, u)
			local pages = {}
			if okHead then
				for _, hp in JournalLogic.pagesOf(head) do
					local ok, page = JournalStore.readPage(p, u, hp.pn)
					if ok and page then
						table.insert(pages, page)
					end
				end
			end
			local events, total = JournalLogic.query(pages, { limit = if type(n) == "number" then n else 20 })
			return { stored = total, last = events, buffered = #Journal.buffered(u), pn = JournalLogic.headPn(head) }
		end
	)
end

return Journal
