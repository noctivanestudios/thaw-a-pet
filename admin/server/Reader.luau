--!strict
-- The admin console's reads (spec rev 164, ADM-01): player search, the player card, the journal, the trade
-- list and ledgers, stored versions, the running servers, the live-ops record and the audit log. Reads only:
-- nothing here writes (ProfileStore's GetAsync opens no session). Journal pages are cached for 30 s per
-- player and channel so paging through them costs no extra DataStore reads.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local GameData = ServerScriptService.GameData
local AdminAudit = require(GameData.AdminAudit)
local AdminGate = require(GameData.AdminGate)
local BanLogic = require(GameData.BanLogic)
local EconomyDays = require(GameData.EconomyDays)
local Items = require(GameData.AdminItems)
local JournalLogic = require(GameData.JournalLogic)
local JournalStore = require(GameData.JournalStore)
local Stores = require(GameData.Stores)
local PetReg = require(GameData.PetReg)
local Pv = require(GameData.PetProvenance)
local TradeJournal = require(GameData.TradeJournal)
local TradeLogic = require(ReplicatedStorage.Shared.Logic.TradeLogic)
local EconomyLogic = require(ReplicatedStorage.Shared.Logic.EconomyLogic)
local LiveOpsLogic = require(ReplicatedStorage.Shared.Logic.LiveOpsLogic)
local KillSwitches = require(ReplicatedStorage.Shared.Config.KillSwitches)
local KillLogic = require(ReplicatedStorage.Shared.Logic.KillLogic)
local PetsConfig = require(ReplicatedStorage.Shared.Config.Pets)
local AdminProtocol = require(ReplicatedStorage.AdminShared.AdminProtocol)
local Channels = require(script.Parent.Channels)

local Reader = {}

Reader.JOURNAL_CACHE = 30
Reader.VERSIONS = 10

type Channel = Channels.Channel

local function count(t: any): number
	local n = 0
	if type(t) == "table" then
		for _ in t do
			n += 1
		end
	end
	return n
end

-- A trade id as the game makes it (a GUID; an admin revert adds "-R" and a digit).
function Reader.tradeId(x: any): string?
	if type(x) == "string" and #x >= 8 and #x <= 44 and string.match(x, "^[%w%-]+$") then
		return x
	end
	return nil
end

-- Player search ------------------------------------------------------------------------------------------

function Reader.findUser(query: any): (any, string?)
	if type(query) ~= "string" then
		return nil, "type a UserId or a username"
	end
	local q = string.gsub(query, "^%s*(.-)%s*$", "%1")
	local asNumber = tonumber(q)
	if asNumber and AdminGate.userId(asNumber) then
		local ok, name = pcall(function(): string
			return Players:GetNameFromUserIdAsync(asNumber)
		end)
		return { userId = asNumber, name = if ok then name else nil }, nil
	end
	if #q < 3 or #q > 20 or not string.match(q, "^[%w_]+$") then
		return nil, "a username is 3-20 letters, digits or _"
	end
	local ok, userId = pcall(function(): number
		return Players:GetUserIdFromNameAsync(q)
	end)
	if not ok then
		return nil, "no such username"
	end
	return { userId = userId, name = q }, nil
end

-- The player card ------------------------------------------------------------------------------------------

local function petRow(rec: any): { [string]: any }
	local sp = PetsConfig.byId[rec.sp]
	local pv = Pv.get(rec)
	return {
		id = rec.id,
		sp = rec.sp,
		name = if sp then sp.name else rec.sp,
		rarity = if sp then sp.rarity else "?",
		va = rec.va,
		sz = rec.sz,
		stars = rec.stars,
		sk = rec.sk,
		lk = rec.lk == true,
		fz = rec.fz,
		origin = pv.o,
		originAt = pv.t,
		audit = pv.a,
		latest = if type(pv.tr) == "table" and #pv.tr > 0 then Pv.expand(pv.tr[#pv.tr]) else nil,
		bd = rec.bd == true,
		src = rec.src,
		at = rec.at,
		nick = if type(rec.nn) == "string" then rec.nn else nil,
	}
end

-- The stored profile (view only) or nil; err when the read failed.
function Reader.view(ch: Channel, userId: number): (any?, string?)
	local ok, prof = pcall(function(): any
		return ch.profiles:GetAsync(Stores.profileKey(userId))
	end)
	if not ok then
		return nil, `profile read failed: {prof}`
	end
	return prof, nil
end

function Reader.sessionOf(prof: any): { [string]: any }?
	local s = if type(prof) == "table" then prof.Session else nil
	if type(s) == "table" then
		return { place = s.PlaceId, job = s.JobId }
	end
	return nil
end

function Reader.profile(ch: Channel, userId: number): (any, string?)
	local prof, err = Reader.view(ch, userId)
	if err then
		return nil, err
	end
	local banOk, ban = ch.bans.get(BanLogic.key(userId))
	local ok, sec = ch.security.get(`S_{userId}`)
	local security = if ok and type(sec) == "table"
		then { tier = sec.tier, signals = sec.cnt, cases = if type(sec.cases) == "table" then #sec.cases else 0 }
		else nil
	if prof == nil then
		return { exists = false, userId = userId, ban = if banOk then ban else nil }, nil
	end
	local d = prof.Data
	local pets = {}
	for _, rec in (if type(d.pets) == "table" then d.pets else {}) do
		if type(rec) == "table" then
			table.insert(pets, petRow(rec))
		end
	end
	table.sort(pets, function(a, b)
		return (a.at or 0) > (b.at or 0)
	end)
	local heater = EconomyLogic.heater(tonumber(d.heater) or 1)
	local keyInfo = prof.KeyInfo
	local lastSave = if typeof(keyInfo) == "Instance" and keyInfo:IsA("DataStoreKeyInfo")
		then math.floor(keyInfo.UpdatedTime / 1000)
		else nil
	local zones = {}
	for id, on in (if type(d.zones) == "table" then d.zones else {}) do
		if on == true then
			table.insert(zones, id)
		end
	end
	table.sort(zones)
	local areas = {}
	for id, at in (if type(d.areas) == "table" then d.areas else {}) do
		table.insert(areas, { id = id, at = at })
	end
	local session = Reader.sessionOf(prof)
	local beat = if session and type(session.job) == "string" then ch.server(session.job) else nil
	return {
		exists = true,
		items = Items.card(d, os.time(), session ~= nil, beat, userId),
		security = security,
		userId = userId,
		version = d.version,
		tradeBlock = if type(d.sec) == "table" then d.sec.tradeBlock else nil,
		coins = d.coins,
		heater = d.heater,
		heaterName = heater.name,
		heat = heater.heat,
		gear = { beam = d.beam, boots = d.boots, net = d.net },
		boosts = d.boosts,
		zones = zones,
		areas = areas,
		pets = pets,
		petCount = #pets,
		stats = d.stats,
		purchases = count(d.purchases),
		pendingGrants = count(d.pendingGrants),
		pendingTrade = d.pendingTrade,
		lastSeen = d.lastSeen,
		lastSave = lastSave,
		session = Reader.sessionOf(prof),
		ban = if banOk then ban else nil,
		banned = banOk and BanLogic.banned(ban, os.time()),
	},
		nil
end

-- Journal ----------------------------------------------------------------------------------------------------

type Cached = { at: number, head: any, pages: { any }, missing: number }
local journalCache: { [string]: Cached } = {}

local function journalPages(ch: Channel, userId: number, fresh: boolean): (Cached?, string?)
	local key = `{ch.id}:{userId}`
	local hit = journalCache[key]
	if hit and not fresh and os.clock() - hit.at < Reader.JOURNAL_CACHE then
		return hit, nil
	end
	local ok, head = JournalStore.readHead(ch.journal, userId)
	if not ok then
		return nil, "journal head read failed"
	end
	local pages = {}
	local missing = 0
	for _, hp in JournalLogic.pagesOf(head) do
		local pageOk, page = JournalStore.readPage(ch.journal, userId, hp.pn)
		if pageOk and page then
			table.insert(pages, page)
		else
			missing += 1
		end
	end
	local entry: Cached = { at = os.clock(), head = head, pages = pages, missing = missing }
	journalCache[key] = entry
	return entry, nil
end

-- args: { userId, kinds?: {string}, from?: number, to?: number, page?: number (1 = newest), fresh?: boolean }
function Reader.journal(ch: Channel, args: any): (any, string?)
	local userId = AdminGate.userId(args.userId)
	if not userId then
		return nil, "userId"
	end
	local cached, err = journalPages(ch, userId, args.fresh == true)
	if not cached then
		return nil, err
	end
	local kinds: { [string]: boolean }? = nil
	if type(args.kinds) == "table" then
		local set: { [string]: boolean } = {}
		for _, k in args.kinds do
			if JournalLogic.known(k) then
				set[k] = true
			end
		end
		if next(set) ~= nil then
			kinds = set
		end
	end
	local page = AdminGate.int(args.page, 1, 10000) or 1
	local from = if type(args.from) == "number" and args.from == args.from then args.from else nil
	local to = if type(args.to) == "number" and args.to == args.to then args.to else nil
	local events, total = JournalLogic.query(cached.pages, {
		kinds = kinds,
		from = from,
		to = to,
		offset = (page - 1) * AdminProtocol.PAGE,
		limit = AdminProtocol.PAGE,
	})
	local days, unavailable = nil :: any, false
	if kinds and kinds.coins and page == 1 then
		local readOk, raw = ch.security.get(EconomyDays.key(userId))
		local ok, value = pcall(EconomyDays.decode, raw)
		ok = readOk and ok
		unavailable = not ok
			or (value ~= nil and (type(value) ~= "table" or value.u ~= userId or type(value.days) ~= "table"))
		if not unavailable then
			days = {}
			for _, row in (if value then value.days else {}) do
				if (not from or row.last >= from) and (not to or row.first <= to) then
					table.insert(days, row)
				end
			end
		end
	end
	local checked = {}
	for i, e in events do
		if e.k == "coins" and e.d then
			local delta = EconomyDays.drift(e.d)
			checked[tostring(i)] = if delta == nil
				then "legacy"
				elseif e.d.counterDrop then "earned counter decreased"
				elseif delta == 0 then "reconciled"
				else `drift {delta}`
		end
	end
	return {
		userId = userId,
		days = days,
		daysUnavailable = unavailable,
		reconciled = checked,
		events = events,
		total = total,
		page = page,
		pages = math.max(1, math.ceil(total / AdminProtocol.PAGE)),
		stored = #cached.pages,
		missing = cached.missing,
		headPn = JournalLogic.headPn(cached.head),
		kinds = JournalLogic.kinds(),
	},
		nil
end

-- Trades -------------------------------------------------------------------------------------------------------

function Reader.trades(ch: Channel, args: any): (any, string?)
	local userId = AdminGate.userId(args.userId)
	if not userId then
		return nil, "userId"
	end
	local ok, index = JournalStore.readIndex(ch.journal, userId)
	if not ok then
		return nil, "trade index read failed"
	end
	local list = if type(index) == "table" and type(index.ids) == "table" then index.ids else {}
	local page = AdminGate.int(args.page, 1, 10000) or 1
	local out = {}
	local first = #list - (page - 1) * AdminProtocol.PAGE
	for i = first, math.max(1, first - AdminProtocol.PAGE + 1), -1 do
		table.insert(out, list[i])
	end
	return {
		userId = userId,
		trades = out,
		total = #list,
		page = page,
		pages = math.max(1, math.ceil(#list / AdminProtocol.PAGE)),
		dropped = if type(index) == "table" then index.dropped else 0,
	},
		nil
end

function Reader.ledger(ch: Channel, args: any): (any, string?)
	local id = Reader.tradeId(args.id)
	if not id then
		return nil, "trade id"
	end
	if args.uid ~= nil then
		if type(args.uid) ~= "string" or #args.uid < 1 or #args.uid > 48 then
			return nil, "pet id"
		end
		return PetReg.chain(args.uid, id, function(cursor)
			if not Reader.tradeId(cursor) then
				return nil
			end
			local ok, record = ch.trades.get(TradeJournal.key(cursor))
			return if ok then record else nil
		end, 6),
			nil
	end
	local ok, value = ch.trades.get(TradeJournal.key(id))
	if not ok then
		return nil, "ledger read failed"
	end
	if value == nil then
		return nil, "no ledger for this id (never decided, or another channel)"
	end
	local reverts = {}
	if not string.find(id, "-R%d$") then
		for n = 1, 3 do
			local rOk, rv = ch.trades.get(TradeJournal.key(`{id}-R{n}`))
			if rOk and type(rv) == "table" then
				table.insert(reverts, { id = `{id}-R{n}`, state = rv.state, at = rv.at })
			end
		end
	end
	-- Old recovery decisions may contain the whole held pet. Project only
	-- trade fields for the console, leaving the immutable receipt untouched.
	local names = {}
	local ledger = table.clone(value)
	for _, key in { "a", "b" } do
		local side = value[key]
		if type(side) == "table" and type(side.give) == "table" then
			local visible = table.clone(side)
			local give = {}
			for _, rec in side.give do
				local sp = PetsConfig.byId[rec.sp]
				names[rec.id] = if sp then sp.name else rec.sp
				local card = TradeLogic.card(rec)
				card.pv, card.src, card.ra, card.inc = rec.pv, rec.src, rec.ra, rec.inc
				card.ot = rec.ot or rec.at
				table.insert(give, card)
			end
			visible.give = give
			ledger[key] = visible
		end
	end
	return { id = id, ledger = ledger, reverts = reverts, names = names }, nil
end

-- Stored versions (rollback) ---------------------------------------------------------------------------------------

-- args: { userId, before?: number (ms, older than) }
function Reader.versions(ch: Channel, args: any): (any, string?)
	local userId = AdminGate.userId(args.userId)
	if not userId then
		return nil, "userId"
	end
	if Channels.MOCK then
		return nil, "stored versions are not available on mock data"
	end
	local before = if type(args.before) == "number" and args.before == args.before then args.before else nil
	local out = {}
	local ok, err = pcall(function()
		local query = ch.profiles:VersionQuery(Stores.profileKey(userId), Enum.SortDirection.Descending, nil, before)
		for _ = 1, Reader.VERSIONS do
			local prof = query:NextAsync()
			if prof == nil then
				break
			end
			local info = prof.KeyInfo
			local d = prof.Data
			table.insert(out, {
				version = info.Version,
				created = math.floor(info.CreatedTime / 1000),
				ms = info.CreatedTime,
				coins = d.coins,
				heater = d.heater,
				pets = count(d.pets),
				ver = d.version,
			})
		end
	end)
	if not ok then
		return nil, `version query failed: {err}`
	end
	return { userId = userId, versions = out }, nil
end

-- Servers, live-ops, audit --------------------------------------------------------------------------------------

function Reader.servers(ch: Channel): (any, string?)
	local ok, list = ch.servers()
	if not ok then
		return nil, "server list read failed (MemoryStore; Studio uses its own scope)"
	end
	local out = {}
	for _, e in list do
		local v = if type(e.value) == "table" then e.value else {}
		table.insert(out, {
			job = e.key,
			players = v.p,
			max = v.max,
			place = v.pl,
			started = v.st,
			at = v.at,
			version = v.v,
			ops = v.ops,
			paused = v.paused,
			economy = v.economy,
			kill = v.kill, -- SAFE-05: { r = record rev, k = read yet, on = "id,id" }
		})
	end
	table.sort(out, function(a, b)
		return (a.players or 0) > (b.players or 0)
	end)
	return { servers = out, mock = Channels.MOCK }, nil
end

function Reader.liveops(ch: Channel): (any, string?)
	local ok, value = ch.liveOps.get(LiveOpsLogic.KEY)
	if not ok then
		return nil, "live-ops read failed"
	end
	local now = os.time()
	local current, issue = LiveOpsLogic.read(value)
	if issue then
		return nil, issue
	end
	local record = LiveOpsLogic.prune(current, now)
	local ops = {}
	for i = #record.ops, 1, -1 do
		local op = record.ops[i]
		local copy = table.clone(op) :: any
		copy.status = LiveOpsLogic.status(op, now)
		local inWindow, a, b = LiveOpsLogic.windowAt(op, now)
		copy.window = if inWindow then { a, b } else nil
		copy.nextStart = if not inWindow then a else nil
		table.insert(ops, copy)
	end
	local active = LiveOpsLogic.activeBoosts(record, now, nil)
	return { rev = record.rev, ops = ops, active = active, now = now }, nil
end

-- Kill switches (spec rev 166, SAFE-05): the record, its MemoryStore mirror, the experience config (the same
-- universe-wide config the game servers read) and each switch's state now.
local function configValue(): (boolean, any)
	local ok, value = pcall(function(): any
		return game:GetService("ConfigService"):GetConfigAsync():GetValue(KillSwitches.CONFIG_KEY)
	end)
	if ok and type(value) == "string" then
		local decoded, out = pcall(function(): any
			return game:GetService("HttpService"):JSONDecode(value)
		end)
		return decoded, if decoded then out else nil
	end
	return ok, value
end

function Reader.kill(ch: Channel): (any, string?)
	local ok, value = ch.liveOps.get(KillSwitches.KEY)
	if not ok then
		return nil, "kill switch record read failed"
	end
	local record = KillLogic.read(value)
	local mirrorOk, mirrorValue = ch.killMirrorRead()
	local configOk, configRaw = configValue()
	local config = if configOk then KillLogic.readConfig(configRaw) else {}
	local now = os.time()
	return {
		rev = record.rev,
		mirrorRev = if mirrorOk then KillLogic.read(mirrorValue).rev else nil,
		mirrorOk = mirrorOk,
		configOk = configOk,
		switches = KillLogic.view(record, config, now),
		now = now,
	},
		nil
end

function Reader.audit(ch: Channel, args: any): (any, string?)
	local userId = if args.userId ~= nil then AdminGate.userId(args.userId) else nil
	if args.userId ~= nil and not userId then
		return nil, "userId"
	end
	local ok, list = AdminAudit.read(ch.admin, userId)
	if not ok then
		return nil, "audit read failed"
	end
	local out = {}
	for i = 1, math.min(#list, 150) do
		table.insert(out, list[i])
	end
	return { userId = userId, entries = out, total = #list }, nil
end

return Reader
