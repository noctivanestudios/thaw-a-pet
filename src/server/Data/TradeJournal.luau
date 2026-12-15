--!strict
-- The durable trade commit (GAME_SPEC §4 Trade "Commit protocol", R11, R40; TRD-02, QLT-03). Pure:
-- every store, save and clock is a port in `Env`, so tests/TradeJournal.spec drives the protocol over a
-- mock store and crashes it after every step. Systems/Trade supplies the real ports (ProfileStore saves,
-- Data/TradeStore's ledger), Data/PlayerData runs `recover` before a loaded profile is used.
--
-- Protocol (one trade id, two profiles A and B):
--   1. check: both profiles here, neither has a pendingTrade, every offered pet still owned, unlocked
--      and not bound, room for the swap; the ledger record is built with both sides' full records
--      (no nickname, rev 50; the Spark grade travels, QLT-03). The server must have the DataStore request
--      budget for the whole commit (env.budgetOk), else it aborts "busy" (security audit M2).
--   2. pendingTrade = id in both profiles, then a save of each that holds it (15 s; any failure or a
--      player leaving aborts: nothing was decided, so nothing moved; the ledger is not written, and a
--      stored pendingTrade is settled at the next load by writing `aborted`). After the save the offers
--      and the room are checked again (audit M3, L6): a pet that left in the meantime aborts "changed".
--   1b. (between 1 and 2) the trade id goes into both players' trade index (env.index, state "open"; Codex
--      audit 2026-12-09 M1): the ledger holds both UserIds and an erasure request finds the user's ledgers
--      through that index, so the entry is stored before any ledger can exist; a failed write aborts "index".
--   3. the ledger key trade_<id> goes from nothing to `committed` (one conditional UpdateAsync). This
--      write is the decision. A ledger that already says `aborted` (a reload of a player that left won
--      the race) aborts. An unknown outcome (store errors) leaves both pendingTrade set: the pets stay
--      locked and the next decision (a retry or the next load) settles it.
--   4. each profile still here applies its side in one step without yielding (`apply`: gives leave,
--      received pets arrive stored, history, stats.trades, pendingTrade cleared), then saves.
-- Load (`recover`): a pendingTrade asks the ledger with "nothing -> aborted" (conditional): committed
-- applies this side, aborted (or the abort it just wrote) clears it. `apply` is idempotent by pet uid
-- and runs only while pendingTrade equals the trade id, so every pet ends with exactly one owner after
-- a leave, a crash or a failed save at any step.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Migrate = require(script.Parent.Migrate)
local Provenance = require(script.Parent.PetProvenance)
local PlaceLogic = require(Shared.Logic.PlaceLogic)
local Products = require(Shared.Products)
local SparkLogic = require(Shared.Logic.SparkLogic)
local TradeLogic = require(Shared.Logic.TradeLogic)

local TradeJournal = {}

TradeJournal.VERSION = 2

type VoucherOffer = TradeLogic.VoucherOffer

export type LedgerSide = {
	u: number, -- userId
	n: string, -- display name at the time (Roblox-moderated, for the history)
	-- spec rev 164 (ANL-02): the username at the time (the admin console's search), optional
	un: string?,
	-- full records this side gives (TradeLogic.card); spec rev 164 adds each pet's original source `src`,
	-- obtained time `ot`, rarity `ra` and income per second `inc` at the trade (env.value)
	give: { { [string]: any } },
	vg: VoucherOffer?, -- version 2 only
	vo: string?, -- "paid" in version 2
}

export type Ledger = {
	v: number,
	id: string,
	state: string, -- "committed" | "aborted"
	at: number, -- os.time() of the decision
	a: LedgerSide?,
	b: LedgerSide?,
	-- spec rev 164 (ANL-02): where it was decided (env.meta: job id, place id, channel, started, the
	-- server's build), and for an admin revert the original trade id, the admin and the reason
	m: { [string]: any }?,
}

export type Applied = {
	removed: { string },
	removedCards: { any }, -- server-side journal details for actual removals only
	followerLeft: boolean,
	added: { any },
	isNew: { [string]: boolean }, -- by received uid: its species was found for the first time
	entry: { [string]: any },
	missing: { string }, -- gives already gone at apply time (must stay empty; Systems/Trade alerts, M3)
	missingVouchers: VoucherOffer,
	gift: boolean,
}

export type Party = { userId: number, name: string, give: { string }, uname: string?, vouchers: VoucherOffer? }

export type Env = {
	profile: (userId: number) -> any?, -- the live profile of this trade's player (nil: left)
	savePending: (userIds: { number }, id: string) -> { [number]: boolean }, -- saved with pendingTrade == id
	decide: (id: string, proposed: Ledger) -> (string?, any?), -- final ledger state and value; nil: unknown
	save: (userId: number) -> (), -- asks for a save (no wait)
	discover: (profile: any, rec: any) -> boolean, -- Pets.discover: true when the species is new
	step: (name: string) -> (), -- after each step (tests and Studio QA crash here)
	now: () -> number,
	cap: number, -- collection cap (R6)
	duplicate: ((number, number, string, string) -> ())?,
	budgetOk: () -> boolean, -- DataStore request budget left for a whole commit (M2)
	-- spec rev 164 (ANL-02, optional): the ledger's `m` (where and when) and a pet's income per second
	meta: (() -> { [string]: any })?,
	value: ((rec: any) -> (number?, string?))?,
	-- Codex audit 2026-12-09 M1: stores the trade id ("open") in every listed user's trade index now; true
	-- only when every write succeeded. Both servers that commit (Systems/Trade, the admin revert) set it.
	index: ((userIds: { number }, id: string, at: number) -> boolean)?,
	voucherPause: (() -> string?)?,
	voucherAllowed: (() -> boolean)?, -- account policy and price levels, rechecked before decision
	voucherSettled: ((number) -> boolean)?, -- no festival save can restore a provisional debit
}

export type Outcome = {
	result: string, -- "done" | "aborted" | "unknown"
	reason: string?,
	ledger: any?,
	applied: { [number]: Applied },
}

function TradeJournal.key(id: string): string
	return `trade_{id}`
end

function TradeJournal.aborted(id: string, at: number): Ledger
	return { v = TradeJournal.VERSION, id = id, state = "aborted", at = at }
end

local function validSide(side: any, version: number): boolean
	if type(side) ~= "table" or type(side.u) ~= "number" or type(side.give) ~= "table" then
		return false
	end
	for _, rec in side.give do
		if
			type(rec) ~= "table"
			or type(rec.id) ~= "string"
			or type(rec.sp) ~= "string"
			or not Provenance.valid(rec.pv)
		then
			return false
		end
	end
	if version == 2 then
		if side.vo ~= "paid" or type(side.vg) ~= "table" then
			return false
		end
		for key, n in side.vg do
			if type(key) ~= "string" or type(n) ~= "number" or n <= 0 or n % 1 ~= 0 then
				return false
			end
		end
	end
	return true
end

-- A value read from the ledger store that this module can act on.
function TradeJournal.isLedger(value: any): boolean
	if type(value) ~= "table" or type(value.id) ~= "string" or (value.v ~= 1 and value.v ~= 2) then
		return false
	end
	if value.state == "aborted" then
		return true
	end
	return value.state == "committed" and validSide(value.a, value.v) and validSide(value.b, value.v)
end

function TradeJournal.hasVouchers(ledger: Ledger): boolean
	local a, b = ledger.a, ledger.b
	return ledger.v == 2
		and ((a ~= nil and a.vg ~= nil and next(a.vg) ~= nil) or (b ~= nil and b.vg ~= nil and next(b.vg) ~= nil))
end

-- Which ledger side is this user's: (mine, theirs) or nil.
local function sidesOf(ledger: any, userId: number): (LedgerSide?, LedgerSide?)
	if ledger.a.u == userId then
		return ledger.a, ledger.b
	elseif ledger.b.u == userId then
		return ledger.b, ledger.a
	end
	return nil, nil
end

local function count(t: { [any]: any }): number
	local n = 0
	for _ in t do
		n += 1
	end
	return n
end

-- A committed decision must still move a retired voucher type. Use the ledger's paid maps and
-- leave the earned inventory and the purchase hold rows untouched.
local function applyVouchers(profile: any, give: VoucherOffer, get: VoucherOffer): VoucherOffer
	local missing: VoucherOffer = {}
	if next(give) == nil and next(get) == nil then
		return missing
	end
	if type(profile.vouchers) ~= "table" then
		profile.vouchers = {}
	end
	if type(profile.voucherStats) ~= "table" then
		profile.voucherStats = {}
	end
	local stack, stats = profile.vouchers, profile.voucherStats
	if type(stats.given) ~= "table" then
		stats.given = {}
	end
	if type(stats.got) ~= "table" then
		stats.got = {}
	end
	for key, n in give do
		local balance = stack[key] or 0
		local debited = math.min(balance, n)
		if debited < n then
			missing[key] = n - debited
		end
		local remaining = balance - debited
		stack[key] = if remaining > 0 then remaining else nil
		stats.given[key] = (stats.given[key] or 0) + debited
	end
	for key, n in get do
		stack[key] = (stack[key] or 0) + n
		stats.got[key] = (stats.got[key] or 0) + n
	end
	return missing
end

-- Applies this user's side of a committed ledger to their profile, in one step without yielding.
-- Runs only while profile.pendingTrade == ledger.id (afterwards it is ""), and by uid: a given pet that
-- is already gone is skipped, a received pet already owned is not added again. Received pets arrive
-- Stored (R40), unlocked, not bound, with their Spark grade (QLT-03) and no nickname (rev 50); the
-- species is discovered (Bestiary) and its best grade noted (§5 album b). The history gets the trade
-- first (newest first, at most 20) and stats.trades one more. nil: nothing to apply.
function TradeJournal.apply(
	profile: any,
	ledger: any,
	userId: number,
	discover: (profile: any, rec: any) -> boolean
): Applied?
	if type(profile) ~= "table" or not TradeJournal.isLedger(ledger) or ledger.state ~= "committed" then
		return nil
	end
	if profile.pendingTrade ~= ledger.id then
		return nil
	end
	local mine, theirs = sidesOf(ledger, userId)
	if not mine or not theirs then
		return nil
	end
	local removed: { string } = {}
	local removedCards: { any } = {}
	local missing: { string } = {}
	local followerLeft = false
	for _, rec in mine.give do
		if profile.pets[rec.id] ~= nil then
			if PlaceLogic.isFollowing(profile, rec.id) then
				followerLeft = true
			end
			PlaceLogic.removePet(profile, rec.id) -- R40: out of its place (a slot stays empty) and the collection
			table.insert(removed, rec.id)
			table.insert(removedCards, TradeLogic.card(rec))
		else
			-- already gone: a remover skipped the pending lock (M3); the decision stands, so the other
			-- side still receives it, and the caller raises an alert
			table.insert(missing, rec.id)
		end
	end
	local added: { any } = {}
	local isNew: { [string]: boolean } = {}
	for _, rec in theirs.give do
		if profile.pets[rec.id] == nil then
			local r = TradeLogic.received(rec, ledger.at)
			r.pv = Provenance.hop(rec, ledger.id)
			Migrate.repairPet(r, r.id, {})
			r.sk = SparkLogic.sanitize(r.sk)
			profile.pets[r.id] = r
			isNew[r.id] = discover(profile, r)
			local entry = profile.album[r.sp]
			if type(entry) == "table" then
				SparkLogic.noteBest(entry, r.sk)
			end
			table.insert(added, r)
		end
	end
	local gave: { any } = {}
	for _, rec in mine.give do
		local outgoing = TradeLogic.historyPet(rec)
		outgoing.id = rec.id
		table.insert(gave, outgoing)
	end
	local got: { any } = {}
	for _, rec in theirs.give do
		table.insert(got, TradeLogic.historyPet(rec))
	end
	local giveVouchers: VoucherOffer = if ledger.v == 2 then mine.vg or {} else {}
	local getVouchers: VoucherOffer = if ledger.v == 2 then theirs.vg or {} else {}
	local missingVouchers = applyVouchers(profile, giveVouchers, getVouchers)
	local entry: { [string]: any } =
		{ id = ledger.id, at = ledger.at, with = theirs.u, name = theirs.n, gave = gave, got = got }
	if next(giveVouchers) ~= nil or next(getVouchers) ~= nil then
		entry.gaveVouchers = table.clone(giveVouchers)
		entry.gotVouchers = table.clone(getVouchers)
		entry.vo = "paid"
	end
	local gift = (#gave == 0 and next(giveVouchers) == nil) or (#got == 0 and next(getVouchers) == nil)
	if type(profile.tradeHistory) ~= "table" then
		profile.tradeHistory = {}
	end
	table.insert(profile.tradeHistory, 1, entry)
	while #profile.tradeHistory > TradeLogic.HISTORY_MAX do
		table.remove(profile.tradeHistory)
	end
	if type(profile.stats) == "table" then
		profile.stats.trades = (tonumber(profile.stats.trades) or 0) + 1
	end
	profile.pendingTrade = ""
	return {
		removed = removed,
		removedCards = removedCards,
		followerLeft = followerLeft,
		added = added,
		isNew = isNew,
		entry = entry,
		missing = missing,
		missingVouchers = missingVouchers,
		gift = gift,
	}
end

local function tradeCount(profile: any): number
	local stats = if type(profile) == "table" then profile.stats else nil
	local n = if type(stats) == "table" then tonumber(stats.trades) else nil
	return if n and n == n and n >= 0 then n else 0
end

-- How many trades (reverts included) `current` applied after `old` saved: stats.trades grows in the same
-- step as the pets move (`apply`), so it is a durable watermark of the save itself. The admin rollback
-- refuses a version that a trade came after (Codex audit 2026-12-09 H1: the trade index alone can miss
-- one, its write is best effort). A save without the counter counts as 0 (the refusal errs safe).
function TradeJournal.tradesAfter(old: any, current: any): number
	return math.max(0, tradeCount(current) - tradeCount(old))
end

local function pendingOf(profile: any): string
	local p = profile.pendingTrade
	return if type(p) == "string" then p else ""
end

-- Clears pendingTrade = id in every profile still here and asks for a save (an abort before the
-- decision: nothing moved; a stored pendingTrade left behind is settled as aborted at the next load).
local function clearPending(env: Env, parties: { Party }, id: string)
	for _, party in parties do
		local p = env.profile(party.userId)
		if p and p.pendingTrade == id then
			p.pendingTrade = ""
			env.save(party.userId)
		end
	end
end

-- Room for the swap in both profiles (R6 cap).
local function roomFor(env: Env, parties: { Party }, profiles: { any }): boolean
	for i, party in parties do
		local other = parties[if i == 1 then 2 else 1]
		if not TradeLogic.hasRoom(count(profiles[i].pets), #party.give, #other.give, env.cap) then
			return false
		end
	end
	return true
end

local function voucherRefusal(env: Env, parties: { Party }, profiles: { any }): string?
	local first: VoucherOffer = parties[1].vouchers or {}
	local second: VoucherOffer = parties[2].vouchers or {}
	if next(first) == nil and next(second) == nil then
		return nil
	end
	local paused = if env.voucherPause then env.voucherPause() else nil
	if paused then
		return paused
	end
	if env.voucherAllowed and not env.voucherAllowed() then
		return "voucher policy"
	end
	local now = env.now()
	for i, party in parties do
		local profile = profiles[i]
		-- Only a grant the current receipt handler can deliver could change paid stack room.
		for _, entry in profile.pendingGrants or {} do
			local offer = if type(entry) == "table" then Products.byKey[entry.k] else nil
			if offer and offer.grant == "voucher" then
				return "grant waiting"
			end
		end
		if env.voucherSettled and not env.voucherSettled(party.userId) then
			return "busy"
		end
		local give: VoucherOffer = party.vouchers or {}
		local get: VoucherOffer = parties[TradeLogic.other(i)].vouchers or {}
		local refusal = TradeLogic.checkVouchers(profile, give, now)
		if refusal then
			return refusal
		end
		if not TradeLogic.vouchersFit(profile, give, get) then
			return "their vouchers full"
		end
	end
	return nil
end

local function aborted(reason: string): Outcome
	return { result = "aborted", reason = reason, ledger = nil, applied = {} }
end

-- Preserve the byte budget without handing the store half a UTF-8 character.
function TradeJournal.bytePrefix(text: string, limit: number): string
	local prefix = string.sub(text, 1, limit)
	local _, invalid = utf8.len(prefix)
	return if invalid then string.sub(prefix, 1, invalid - 1) else prefix
end

-- A positive list for every writer, including staff reversals. Never leak
-- private profile fields or conditional holds into the shared trade ledger.
function TradeJournal.auditCard(rec: any, value: ((any) -> (number?, string?))?): { [string]: any }
	local card = TradeLogic.card(rec)
	card.pv = table.clone(Provenance.get(rec))
	card.src = if type(rec.src) == "string" then TradeJournal.bytePrefix(rec.src, 16) else nil
	card.ot = if type(rec.at) == "number" then rec.at else nil
	if value then
		local inc, rarity = value(rec)
		card.inc = if type(inc) == "number" and math.abs(inc) < math.huge
			then math.floor(inc * 100 + 0.5) / 100
			else nil
		card.ra = rarity
	end
	return card
end

-- Runs the commit protocol for two parties (the session's offers). Yields in env.savePending and
-- env.decide. See the module header for the steps and the outcomes.
function TradeJournal.commit(env: Env, id: string, parties: { Party }): Outcome
	assert(#parties == 2, "two parties")
	local profiles: { any } = {}
	for i, party in parties do
		local p = env.profile(party.userId)
		if not p then
			return aborted("left")
		end
		if pendingOf(p) ~= "" then
			return aborted("busy")
		end
		local ok = TradeLogic.checkOffer(p, party.give)
		if not ok then
			return aborted("changed") -- a pet left, was locked or is bound since it was offered
		end
		profiles[i] = p
	end
	if not roomFor(env, parties, profiles) then
		return aborted("full")
	end
	local refusal = voucherRefusal(env, parties, profiles)
	if refusal then
		return aborted(refusal)
	end
	if not env.budgetOk() then
		return aborted("busy") -- the DataStore budget would not carry the whole commit (M2)
	end
	-- Do not remove a pet if the recipient already owns the same id.
	for i, party in parties do
		for _, uid in party.give do
			if profiles[3 - i].pets[uid] ~= nil then
				if env.duplicate and not string.match(uid, "^legacy%-%d+$") then
					env.duplicate(party.userId, parties[3 - i].userId, uid, id)
				end
				return aborted("uid conflict")
			end
		end
	end
	local now = env.now()
	local sides: { LedgerSide } = {}
	for i, party in parties do
		local give = {}
		for _, uid in party.give do
			local rec = profiles[i].pets[uid]
			local card = TradeJournal.auditCard(rec, env.value)
			if string.match(rec.id, "^legacy%-%d+$") and not card.pv.k then
				card.pv.k = id .. "-" .. tostring(i) .. "-" .. tostring(#give + 1)
			end
			table.insert(give, card)
		end
		sides[i] = {
			u = party.userId,
			n = TradeJournal.bytePrefix(party.name, 32),
			un = if party.uname then TradeJournal.bytePrefix(party.uname, 32) else nil,
			give = give,
			vg = table.clone(party.vouchers or {}),
			vo = "paid",
		} -- compact (M2)
	end
	local ledger: Ledger =
		{ v = TradeJournal.VERSION, id = id, state = "committed", at = now, a = sides[1], b = sides[2] }
	if env.meta then
		local ok, m = pcall(env.meta)
		if ok and type(m) == "table" then
			ledger.m = m
		end
	end
	if not TradeJournal.isLedger(ledger) then
		return aborted("invalid record")
	end
	env.step("checked")
	-- 1b. the trade id in both indexes before the ledger can hold their UserIds (M1). Before step 2, so the
	-- re-check after the pending save stays right before the decision; nothing is set yet on a failure
	if env.index and not env.index({ parties[1].userId, parties[2].userId }, id, now) then
		return aborted("index")
	end
	env.step("indexed")

	-- 2. pendingTrade in both profiles, durably
	for _, p in profiles do
		p.pendingTrade = id
	end
	env.step("pendingSet")
	local saved = env.savePending({ parties[1].userId, parties[2].userId }, id)
	env.step("pendingSaved")
	-- a player who left before the decision cancels the trade (their stored pendingTrade is settled
	-- as aborted at their next load); committing would be safe too, but nobody would see it happen
	local left = env.profile(parties[1].userId) == nil or env.profile(parties[2].userId) == nil
	if left or not (saved[parties[1].userId] and saved[parties[2].userId]) then
		clearPending(env, parties, id)
		return aborted(if left then "left" else "save")
	end
	-- the saves yielded (up to SAVE_TIMEOUT): check the offers and the room again right before the
	-- irreversible write (M3, L6). Catches went on meanwhile; a remover that skipped the lock shows here.
	for i, party in parties do
		local p = env.profile(party.userId)
		if p ~= profiles[i] or pendingOf(p) ~= id or not TradeLogic.checkOffer(p, party.give) then
			clearPending(env, parties, id)
			return aborted("changed")
		end
	end
	if not roomFor(env, parties, profiles) then
		clearPending(env, parties, id)
		return aborted("full")
	end

	refusal = voucherRefusal(env, parties, profiles)
	if refusal then
		clearPending(env, parties, id)
		return aborted(refusal)
	end

	-- 3. the decision
	local state, value = env.decide(id, ledger)
	env.step("decided")
	if state == nil then
		return { result = "unknown", reason = "ledger", ledger = nil, applied = {} }
	end
	if state == "committed" and (not TradeJournal.isLedger(value) or value.id ~= id) then
		return { result = "unknown", reason = "ledger unreadable", ledger = nil, applied = {} }
	end
	if state ~= "committed" then
		clearPending(env, parties, id)
		return aborted("ledger")
	end

	-- 4. apply each side still here (the others apply at their next load)
	local applied: { [number]: Applied } = {}
	for i, party in parties do
		local p = env.profile(party.userId)
		if p then
			local res = TradeJournal.apply(p, value, party.userId, env.discover)
			if res then
				applied[party.userId] = res
			end
			env.save(party.userId)
		end
		env.step(`applied{i}`)
	end
	return { result = "done", reason = nil, ledger = value, applied = applied }
end

export type RecoverEnv = {
	decide: (id: string, proposed: Ledger) -> (string?, any?),
	discover: (profile: any, rec: any) -> boolean,
	now: () -> number,
}

-- Settles a loaded profile's pendingTrade before it is used. Returns (ok, what, applied?): ok false
-- when the ledger could not be read or holds an unreadable committed record (the caller ends the
-- session with the busy message; R17: never play on an unsettled save). `what`: "none", "applied",
-- "aborted", "foreign" (a committed trade this user is not part of: cleared).
function TradeJournal.recover(env: RecoverEnv, profile: any, userId: number): (boolean, string, Applied?)
	local id = pendingOf(profile)
	if id == "" then
		return true, "none", nil
	end
	local state, value = env.decide(id, TradeJournal.aborted(id, env.now()))
	if state == nil then
		return false, "ledger unknown", nil
	end
	if state == "committed" then
		if not TradeJournal.isLedger(value) or value.id ~= id then
			return false, "ledger unreadable", nil
		end
		local mine = sidesOf(value, userId)
		if not mine then
			profile.pendingTrade = ""
			return true, "foreign", nil
		end
		local res = TradeJournal.apply(profile, value, userId, env.discover)
		return true, "applied", res
	end
	profile.pendingTrade = ""
	return true, "aborted", nil
end

return TradeJournal
