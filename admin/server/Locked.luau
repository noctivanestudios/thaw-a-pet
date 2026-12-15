--!strict
-- Admin writes that need the whole save (spec rev 164, ADM-03): a trade revert and a profile
-- rollback. Both only run while the players are offline (the stored session is empty; a Kick comes first),
-- and both lock each profile with a ProfileStore session of their own before they change anything, so a
-- live session is never overwritten (ProfileStore StartSessionAsync with Cancel after Config.LOCK_WAIT).
-- The locked save is migrated exactly as the game's load does (Data/Migrate), so the console must be
-- republished whenever the game's save version changes (Migrate.supported refuses newer saves).
--
-- * Revert: the original trade's pets go back through the game's own commit protocol (Data/TradeJournal,
--   ledger key `trade_<id>-R<n>`, ledger `m` = admin, reason, original id). Only when every pet is still
--   with its receiver and tradeable; a pet's lock is lifted for the revert (logged). Otherwise the preview
--   lists why and the per-pet fixes (Add a pet / Remove a pet actions) for the admin to apply one by one.
-- * Rollback: the save goes back to a stored DataStore version (ProfileStore VersionQuery / GetAsync with a
--   version; versions are kept 30 days after they are overwritten). Refused when a trade was committed
--   after that version (pets would be duplicated); the current receipts (`purchases`, `pendingGrants`) are
--   kept so no purchase is granted twice; purchases made after the version are listed for manual re-grant.

local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local GameData = ServerScriptService.GameData
local AdminGate = require(GameData.AdminGate)
local JournalLogic = require(GameData.JournalLogic)
local JournalStore = require(GameData.JournalStore)
local Migrate = require(GameData.Migrate)
local Stores = require(GameData.Stores)
local PetReg = require(GameData.PetReg)
local Origin = require(GameData.PetProvenance)
local Freeze = require(ReplicatedStorage.Shared.Logic.FreezeLogic)
local TradeJournal = require(GameData.TradeJournal)
local Economy = require(ReplicatedStorage.Shared.Config.Economy)
local PetsConfig = require(ReplicatedStorage.Shared.Config.Pets)
local EconomyLogic = require(ReplicatedStorage.Shared.Logic.EconomyLogic)
local SparkLogic = require(ReplicatedStorage.Shared.Logic.SparkLogic)
local TradeLogic = require(ReplicatedStorage.Shared.Logic.TradeLogic)
local Channels = require(script.Parent.Channels)
local Config = require(script.Parent.Config)
local Reader = require(script.Parent.Reader)
local Writer = require(script.Parent.Writer)

local Locked = {}

Locked.SAVE_WAIT = 15
Locked.REVERTS = 3 -- revert attempts per trade (ids <id>-R1..R3)

type Channel = Channels.Channel
type Admin = Writer.Admin

local deepCopy = Writer.deepCopy

local function count(t: any): number
	local n = 0
	if type(t) == "table" then
		for _ in t do
			n += 1
		end
	end
	return n
end

local function petName(sp: any): string
	local s = if type(sp) == "string" then PetsConfig.byId[sp] else nil
	return if s then s.name else tostring(sp)
end

-- Sessions ----------------------------------------------------------------------------------------------

local function lock(ch: Channel, userId: number): (any?, string?)
	local started = os.clock()
	local ok, profile = pcall(function(): any
		return ch.profiles:StartSessionAsync(Stores.profileKey(userId), {
			Steal = false,
			Cancel = function(): boolean
				return os.clock() - started > Config.LOCK_WAIT
			end,
		})
	end)
	if not ok then
		return nil, `lock failed: {profile}`
	end
	if profile == nil then
		return nil, `the save of {userId} is in use (online, or another admin holds it)`
	end
	return profile, nil
end

-- Saves now and waits for a write whose data passes `confirm`.
local function saveWait(profile: any, confirm: (saved: any) -> boolean): boolean
	if not profile:IsActive() then
		return false
	end
	local done = false
	local conn = profile.OnAfterSave:Connect(function(saved: any)
		local ok, passed = pcall(confirm, saved)
		if ok and passed == true then
			done = true
		end
	end)
	profile:Save()
	local deadline = os.clock() + Locked.SAVE_WAIT
	while not done and os.clock() < deadline and profile:IsActive() do
		task.wait(0.1)
	end
	conn:Disconnect()
	return done
end

-- Ends the session (its final save) and waits for that write.
local function finish(profile: any): boolean
	if not profile:IsActive() then
		return false
	end
	local done = false
	local conn = profile.OnAfterSave:Connect(function()
		done = true
	end)
	profile:EndSession()
	local deadline = os.clock() + Locked.SAVE_WAIT
	while not done and os.clock() < deadline do
		task.wait(0.1)
	end
	conn:Disconnect()
	return done
end

-- Migrates the locked save as the game's load does. nil, or why it cannot be used.
local function prepare(profile: any): string?
	local supported, reason = Migrate.supported(profile.Data)
	if not supported then
		return `save not supported by this console ({reason or "newer version"}): republish the admin place`
	end
	local ok, err = pcall(function()
		local migrated = deepCopy(profile.Data)
		Migrate.run(migrated)
		Migrate.sanitize(migrated)
		profile.Data = migrated
		profile:Reconcile()
	end)
	return if ok then nil else `migration failed: {err}`
end

local function journal(ch: Channel, userId: number, kind: string, data: { [string]: any })
	local pn = JournalStore.readPn(ch.journal, userId)
	if pn == nil then
		warn(`[Admin] journal of {userId} not readable: event {kind} not stored`)
		return
	end
	local ev = JournalLogic.event(os.time(), kind, data)
	if ev then
		JournalStore.append(ch.journal, userId, pn, { ev }, `adm{string.sub(Writer.newId(), 1, 8)}`)
	end
end

local function budgetOk(): boolean
	local ok, n = pcall(function(): number
		return DataStoreService:GetRequestBudgetForRequestType(Enum.DataStoreRequestType.UpdateAsync)
	end)
	return not ok or n >= 8
end

-- Trade revert --------------------------------------------------------------------------------------------

type PetPlan = {
	uid: string,
	sp: string,
	name: string,
	from: number, -- the original giver (gets it back)
	holder: number, -- the original receiver (gives it back)
	status: string, -- "ok" | "locked" | "gone" | "bound" | "shelved"
	card: { [string]: any },
}

-- An owner can receive the same UID again in a later deal. Only the
-- most recent handoff can be reversed, even if both parties still match.
local function returnStatus(data: any, card: any, id: string): string
	local rec = data.pets[card.id]
	if type(rec) ~= "table" then
		return "gone"
	end
	if rec.fz or Freeze.blocked(data, os.time()) then
		return "under review"
	end
	local trail = Origin.get(rec).tr
	local last = if type(trail) == "table" then trail[#trail] else nil
	if rec.sp ~= card.sp or type(last) ~= "string" or Origin.expand(last) ~= id then
		return "trade history changed"
	end
	if rec.bd then
		return "bound"
	end
	if PetsConfig.isShelved(rec.sp) then
		return "shelved"
	end
	return TradeLogic.offerBlock(data, card.id) or "ok"
end

-- The revert plan of trade `id` against the stored saves: (plan) or (nil, why, plan?) when it cannot run.
local function revertPlan(ch: Channel, id: string): (any?, string?, any?)
	if string.find(id, "-R%d$") then
		return nil, "this is a revert itself: trade the pets back with a new revert of the original", nil
	end
	local ok, ledger = ch.trades.get(TradeJournal.key(id))
	if not ok then
		return nil, "ledger read failed", nil
	end
	if not TradeJournal.isLedger(ledger) then
		return nil, "no ledger for this trade id on this channel", nil
	end
	if ledger.state ~= "committed" then
		return nil, `the trade was not committed ({ledger.state}): nothing moved`, nil
	end
	if ledger.revert or (type(ledger.m) == "table" and ledger.m.revert) then
		return nil, "this transfer is already a reversal", nil
	end
	if TradeJournal.hasVouchers(ledger) then
		return nil, "this trade includes paid vouchers and requires a recovery case", nil
	end
	local revId: string? = nil
	for n = 1, Locked.REVERTS do
		local rid = `{id}-R{n}`
		local rOk, rv = ch.trades.get(TradeJournal.key(rid))
		if not rOk then
			return nil, "ledger read failed", nil
		end
		if type(rv) == "table" and rv.state == "committed" then
			return nil, `already reverted ({rid})`, nil
		end
		if rv == nil and revId == nil then
			revId = rid
		end
	end
	if revId == nil then
		return nil, "every revert attempt id is used: fix the pets by hand", nil
	end
	local a, b = ledger.a, ledger.b
	local views = {}
	local blockers = {}
	for _, side in { a, b } do
		local prof, err = Reader.view(ch, side.u)
		if err then
			return nil, err, nil
		end
		if prof == nil then
			return nil, `no save for {side.u}`, nil
		end
		views[side.u] = prof.Data
		local session = Reader.sessionOf(prof)
		if session then
			table.insert(blockers, `{side.n} ({side.u}) is online in {session.job}: kick first`)
		end
		local pending = prof.Data.pendingTrade
		if type(pending) == "string" and pending ~= "" then
			table.insert(blockers, `{side.n} has an unsettled trade {pending}: they must join once`)
		end
	end
	local pets: { PetPlan } = {}
	local function plan(giver: any, holder: any)
		local data = views[holder.u]
		for _, card in giver.give do
			local status = returnStatus(data, card, id)
			if status ~= "ok" and status ~= "locked" then
				table.insert(blockers, `{petName(card.sp)} ({card.id}) with {holder.n}: {status}`)
			end
			table.insert(pets, {
				uid = card.id,
				sp = card.sp,
				name = petName(card.sp),
				from = giver.u,
				holder = holder.u,
				status = status,
				card = TradeLogic.card(card),
			})
		end
	end
	plan(a, b)
	plan(b, a)
	for _, side in { a, b } do
		local other = if side == a then b else a
		-- each side gives back what it received (the other's give) and gets back its own give
		if not TradeLogic.hasRoom(count(views[side.u].pets), #other.give, #side.give, Economy.COLLECTION_CAP) then
			table.insert(blockers, `{side.n} has no room for the pets coming back`)
		end
	end
	-- the per-pet fixes an admin can apply by hand (each one its own previewed action)
	local fixes: { any } = {}
	for _, p in pets do
		if p.status ~= "gone" then
			table.insert(fixes, {
				label = `Remove {p.name} from {p.holder}`,
				target = p.holder,
				act = { k = "petRemove", uid = p.uid },
			})
		end
		table.insert(fixes, {
			label = `Give {p.name} back to {p.from}`,
			target = p.from,
			act = { k = "petAdd", sp = p.sp, va = p.card.va, sz = p.card.sz, stars = p.card.stars, sk = p.card.sk },
		})
	end
	local view = {
		id = id,
		revId = revId,
		at = ledger.at,
		a = { u = a.u, n = a.n },
		b = { u = b.u, n = b.n },
		pets = pets,
		blockers = blockers,
		fixes = fixes,
	}
	if #blockers > 0 then
		return nil, "the trade cannot be reverted as a whole (see the reasons and the per-pet fixes)", view
	end
	return { id = id, revId = revId, ledger = ledger }, nil, view
end

local revertKind: Writer.Kind = {
	preview = function(_admin, ch, args)
		local id = Reader.tradeId(args.id)
		if not id then
			return nil, nil, "trade id"
		end
		local planned, why, view = revertPlan(ch, id)
		if not planned then
			return nil, view, why
		end
		return { id = id, parties = { planned.ledger.a.u, planned.ledger.b.u } }, view, nil
	end,
	commit = function(admin, ch, payload, reason)
		local planned, why = revertPlan(ch, payload.id)
		if not planned then
			return nil, why
		end
		local ledger = planned.ledger
		local revId: string = planned.revId
		local a, b = ledger.a, ledger.b
		local sessions: { [number]: any } = {}
		local function endAll()
			for _, s in sessions do
				finish(s)
			end
		end
		for _, side in { a, b } do
			local s, err = lock(ch, side.u)
			if not s then
				endAll()
				return nil, err
			end
			sessions[side.u] = s
			local prepErr = prepare(s)
			if prepErr then
				endAll()
				return nil, prepErr
			end
			local pending = s.Data.pendingTrade
			if type(pending) == "string" and pending ~= "" then
				endAll()
				return nil, `{side.n} has an unsettled trade {pending}: they must join once`
			end
		end
		-- The preview preceded both profile locks. Validate all pets before
		-- lifting even a single owner lock or setting any pending marker.
		for _, owner in { a, b } do
			local holder = if owner == a then b else a
			for _, card in owner.give do
				local status = returnStatus(sessions[holder.u].Data, card, payload.id)
				if status ~= "ok" and status ~= "locked" then
					endAll()
					return nil, status
				end
			end
		end
		-- the pets go back: each holder gives what they received; a lock is lifted for the revert (logged)
		local unlocked = {}
		local function gives(giver: any, holder: any): { string }
			local uids = {}
			local data = sessions[holder.u].Data
			for _, card in giver.give do
				local rec = data.pets[card.id]
				if type(rec) == "table" and rec.lk == true then
					rec.lk = false
					table.insert(unlocked, { u = holder.u, id = card.id })
				end
				table.insert(uids, card.id)
			end
			return uids
		end
		local parties: { TradeJournal.Party } = {
			{ userId = a.u, name = a.n, uname = a.un, give = gives(b, a) },
			{ userId = b.u, name = b.n, uname = b.un, give = gives(a, b) },
		}
		local env: TradeJournal.Env = {
			profile = function(userId: number): any?
				local s = sessions[userId]
				return if s and s:IsActive() then s.Data else nil
			end,
			savePending = function(userIds: { number }, id: string): { [number]: boolean }
				local out = {}
				for _, u in userIds do
					local s = sessions[u]
					out[u] = s ~= nil
						and saveWait(s, function(saved: any): boolean
							return type(saved) == "table" and saved.pendingTrade == id
						end)
				end
				return out
			end,
			decide = function(id: string, proposed: any): (string?, any?)
				local seen: any = nil
				local wrote = ch.trades.update(TradeJournal.key(id), function(old: any): any
					if old == nil then
						seen = proposed
						return proposed
					end
					seen = old
					return nil
				end)
				if not wrote or type(seen) ~= "table" then
					return nil, nil
				end
				return seen.state, seen
			end,
			save = function(userId: number)
				local s = sessions[userId]
				if s and s:IsActive() then
					s:Save()
				end
			end,
			discover = function(profile: any, rec: any): boolean
				local entry = profile.album[rec.sp]
				local isNew = false
				if type(entry) ~= "table" then
					entry = { d = true, v = {} }
					profile.album[rec.sp] = entry
					isNew = true
				elseif not entry.d then
					entry.d = true
					isNew = true
				end
				if type(entry.v) ~= "table" then
					entry.v = {}
				end
				entry.v.base = true
				if rec.va ~= "normal" then
					entry.v[rec.va] = true
				end
				SparkLogic.noteBest(entry, rec.sk)
				return isNew
			end,
			step = function(_name: string) end,
			now = os.time,
			cap = Economy.COLLECTION_CAP,
			budgetOk = budgetOk,
			meta = function(): { [string]: any }
				return {
					job = string.sub(game.JobId, 1, 40),
					place = game.PlaceId,
					ch = ch.id,
					admin = admin.userId,
					adminName = admin.name,
					reason = string.sub(reason, 1, 200),
					revert = payload.id,
				}
			end,
			value = function(rec: any): (number?, string?)
				local sp = PetsConfig.byId[rec.sp]
				if not sp then
					return nil, nil
				end
				return EconomyLogic.petIncome(rec, sp :: any), (sp :: any).rarity
			end,
			-- Codex audit 2026-12-09 M1: the revert id in both indexes before its ledger exists
			index = function(userIds: { number }, id: string, at: number): boolean
				local all = true
				for i, u in userIds do
					local other = userIds[if i == 1 then 2 else 1]
					all = JournalStore.indexTrade(ch.journal, u, { id = id, at = at, w = other, s = "open" }) and all
				end
				return all
			end,
		}
		local out = TradeJournal.commit(env, revId, parties)
		if out.result == "done" then
			local enqueue = PetReg.queue(ch.petReg, function(job, _, conflictReason)
				warn("[Revert] registry review", job.uid, job.row.tr, conflictReason)
			end, function(delay, fn)
				task.delay(delay, fn)
			end, function(id)
				local ok, transfer = ch.trades.get(TradeJournal.key(id))
				return if ok then transfer else nil
			end)
			for _, applied in out.applied do
				for _, rec in applied.added do
					local job = PetReg.job(rec, revId, applied.entry.at, "trade", applied.entry.with)
					if job then
						enqueue(job)
					end
				end
			end
		end
		if out.result == "aborted" then
			for _, u in unlocked do
				local s = sessions[u.u]
				local rec = if s and s:IsActive() then s.Data.pets[u.id] else nil
				if type(rec) == "table" then
					rec.lk = true
				end
			end
		end
		endAll()
		local at = os.time()
		local summary = {
			k = "revert",
			trade = payload.id,
			revert = revId,
			a = a.u,
			b = b.u,
			unlocked = #unlocked,
		}
		if out.result ~= "aborted" then
			for _, pair in { { a, b }, { b, a } } do
				local me, other = pair[1], pair[2]
				JournalStore.indexTrade(ch.journal, me.u, { id = revId, at = at, w = other.u, s = "revert" })
				journal(ch, me.u, "trade", {
					id = revId,
					w = other.u,
					revert = payload.id,
					by = admin.userId,
					gave = #other.give,
					got = #me.give,
				})
			end
		end
		for _, side in { a, b } do
			Writer.audit(ch, admin, {
				id = revId,
				phase = if out.result == "done" then "done" elseif out.result == "unknown" then "unknown" else "failed",
				target = side.u,
				act = summary,
				reason = reason,
				before = { pets = #(if side == a then a.give else b.give) },
				after = { result = out.result },
				note = out.reason,
			})
		end
		if out.result == "aborted" then
			return nil, `revert aborted: {out.reason}`
		end
		return {
			revId = revId,
			result = out.result,
			unlocked = unlocked,
			note = if out.result == "unknown"
				then "The ledger write's outcome is unknown: each player's next join settles it."
				else nil,
		},
			nil
	end,
}

-- Profile rollback -------------------------------------------------------------------------------------------------

local function versionOk(x: any): string?
	if type(x) == "string" and #x >= 4 and #x <= 80 and string.match(x, "^[%w%.%-_]+$") then
		return x
	end
	return nil
end

local function summary(d: any): { [string]: any }
	return {
		coins = d.coins,
		heater = d.heater,
		pets = count(d.pets),
		ver = d.version,
		trades = if type(d.stats) == "table" then d.stats.trades else nil,
	}
end

-- Branch-specific removals keep the legitimate owner's registry row.
-- A newer recovery receipt is therefore also a rollback boundary.
local function recoveryAfter(old: any, current: any): boolean
	local prior = old.sec and old.sec.recoveries
	local applied = current.sec and current.sec.recoveries
	if type(applied) == "table" then
		for key, present in applied do
			if present and (type(prior) ~= "table" or not prior[key]) then
				return true
			end
		end
	end
	return false
end

local function rollbackPlan(ch: Channel, target: number, version: string): (any?, string?, any?)
	local cur, err = Reader.view(ch, target)
	if err then
		return nil, err, nil
	end
	if cur == nil then
		return nil, "this player has no save on this channel", nil
	end
	local ok, old = pcall(function(): any
		return ch.profiles:GetAsync(Stores.profileKey(target), version)
	end)
	if not ok or old == nil then
		return nil, "that version could not be read (expired, wrong id, or mock data)", nil
	end
	local info = old.KeyInfo
	local versionAt = math.floor(info.CreatedTime / 1000)
	local blockers = {}
	local session = Reader.sessionOf(cur)
	if session then
		table.insert(blockers, `the player is online in {session.job}: kick first`)
	end
	local pending = cur.Data.pendingTrade
	if type(pending) == "string" and pending ~= "" then
		table.insert(blockers, `an unsettled trade {pending}: the player must join once`)
	end
	local iOk, index = JournalStore.readIndex(ch.journal, target)
	if not iOk then
		return nil, "trade index read failed", nil
	end
	local trades = {}
	for _, e in (if type(index) == "table" and type(index.ids) == "table" then index.ids else {}) do
		if type(e) == "table" and (e.at or 0) >= versionAt and (e.s == "committed" or e.s == "revert") then
			table.insert(trades, e)
		end
	end
	-- the save's own trade counter too (Codex audit 2026-12-09 H1): the index write is best effort, so a
	-- trade whose index entry was lost shows only here
	if recoveryAfter(old.Data, cur.Data) then
		table.insert(blockers, "a recovery was applied after this version")
	end
	local applied = TradeJournal.tradesAfter(old.Data, cur.Data)
	if #trades > 0 or applied > 0 then
		table.insert(
			blockers,
			`{math.max(#trades, applied)} trade(s) after this version: a rollback would duplicate pets (revert them first or pick a later version)`
		)
	end
	local bought = {}
	for pid, t in (if type(cur.Data.purchases) == "table" then cur.Data.purchases else {}) do
		if type(t) == "number" and t >= versionAt then
			table.insert(bought, { id = pid, at = t })
		end
	end
	local view = {
		target = target,
		version = version,
		versionAt = versionAt,
		now = summary(cur.Data),
		back = summary(old.Data),
		trades = trades,
		tradesApplied = applied,
		purchasesAfter = bought,
		blockers = blockers,
		note = "Receipts stay as they are now (no purchase is granted twice). Re-grant what the purchases after "
			.. "this version bought by hand.",
	}
	if #blockers > 0 then
		return nil, "the rollback cannot run (see the reasons)", view
	end
	return { target = target, version = version, versionAt = versionAt }, nil, view
end

local rollbackKind: Writer.Kind = {
	preview = function(_admin, ch, args)
		local target = AdminGate.userId(args.target)
		local version = versionOk(args.version)
		if not target or not version then
			return nil, nil, "target and version"
		end
		if Channels.MOCK then
			return nil, nil, "rollback needs real DataStore versions (not mock data)"
		end
		local planned, why, view = rollbackPlan(ch, target, version)
		if not planned then
			return nil, view, why
		end
		return planned, view, nil
	end,
	commit = function(admin, ch, payload, reason)
		local planned, why = rollbackPlan(ch, payload.target, payload.version)
		if not planned then
			return nil, why
		end
		local s, err = lock(ch, payload.target)
		if not s then
			return nil, err
		end
		local problem = prepare(s)
		if problem then
			finish(s)
			return nil, problem
		end
		local current = s.Data
		local pending = current.pendingTrade
		if type(pending) == "string" and pending ~= "" then
			finish(s)
			return nil, `an unsettled trade {pending}: the player must join once`
		end
		local ok, old = pcall(function(): any
			return ch.profiles:GetAsync(Stores.profileKey(payload.target), payload.version)
		end)
		if not ok or old == nil then
			finish(s)
			return nil, "that version could not be read again"
		end
		-- H1: checked again under the lock, on the save itself (the plan ran before the lock)
		if recoveryAfter(old.Data, current) then
			finish(s)
			return nil, "a recovery was applied after this version"
		end
		if TradeJournal.tradesAfter(old.Data, current) > 0 then
			finish(s)
			return nil, "a trade was applied to this save after that version: a rollback would duplicate pets"
		end
		local before = summary(current)
		local data = deepCopy(old.Data)
		-- The snapshot may predate vouchers, a trade hold or a review. Never
		-- restore a consumed entitlement, duplicate an earned grant or release a lock.
		if not Migrate.supported(data) then
			finish(s)
			return nil, "unsupported snapshot"
		end
		Migrate.run(data)
		for _, field in
			{
				"purchases",
				"pendingGrants",
				"oneTime",
				"sec",
				"vouchers",
				"earnedItems",
				"unlocks",
				"voucherStats",
				"earnedStats",
				"voucherHolds",
				"achievements",
				"style",
				"boosts",
			}
		do
			data[field] = deepCopy(current[field])
		end
		-- Review state belongs to the current save, including an explicit
		-- clearance. Apply it before repair so malformed historical attributes
		-- can still trigger a new quarantine instead of inheriting an old case.
		if type(data.pets) == "table" then
			for uid, pet in current.pets do
				local prior = data.pets[uid]
				if type(prior) == "table" then
					prior.fz = if pet.fz then deepCopy(pet.fz) else nil
				end
			end
		end
		Migrate.sanitize(data)
		for uid, pet in current.pets do
			local prior = data.pets[uid]
			if pet.fz and not prior then
				finish(s)
				return nil, "a pet under review would be removed"
			end
			if prior then
				prior.pv = deepCopy(pet.pv or prior.pv)
			end
		end
		data.pendingTrade = ""
		-- Do not resurrect admin removals behind the registry tombstone.
		for uid, pet in data.pets do
			if not current.pets[uid] then
				local job = PetReg.job(pet, "rollback", os.time(), "lookup")
				if job then
					local readOk, entry = ch.petReg.get(job.key)
					if not readOk or (entry and entry.st == "remove") then
						finish(s)
						return nil, "registry unavailable or pet removed by staff"
					end
				end
			end
		end
		s.Data = data
		local saved = finish(s)
		local id = Writer.newId()
		Writer.audit(ch, admin, {
			id = id,
			phase = if saved then "done" else "unknown",
			target = payload.target,
			act = { k = "rollback", version = payload.version, versionAt = payload.versionAt },
			reason = reason,
			before = before,
			after = summary(data),
			note = if saved then nil else "the final save was not confirmed in time",
		})
		journal(ch, payload.target, "admin", {
			a = id,
			act = "rollback",
			by = admin.userId,
			v = payload.version,
			vt = payload.versionAt,
		})
		return { id = id, saved = saved, before = before, after = summary(data) }, nil
	end,
}

function Locked.register()
	Writer.register(
		"recovery",
		require(script.Parent.RecoveryKind).new({
			lock = lock,
			saveWait = saveWait,
			finish = finish,
			prepare = prepare,
			view = Reader.view,
			now = os.time,
			newId = Writer.newId,
		})
	)
	Writer.register("revert", revertKind)
	Writer.register("rollback", rollbackKind)
end

return Locked
