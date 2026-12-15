--!strict
-- Admin actions that reach a player's profile while the game holds the session (spec rev 164, ADM-02). The
-- admin place sends each one as a ProfileStore message (ProfileStore:MessageAsync): ProfileStore stores it in
-- the profile key, nudges the server that holds the session to save sooner, and hands it to this handler,
-- which applies it to the live profile and calls `processed`; the message leaves the key in the same save
-- that stores the change, so it is applied once. A player who is offline gets it at the next join (after the
-- profile is migrated and settled). Never a raw write over a live session.
--
-- Pets go through the game's own paths (Pets.grant with source "admin", Pets.remove: trade locks, places,
-- sync, journal); Coins, the heater tier and boosts through Data/AdminActions. Every outcome is journaled and
-- appended to the admin audit log (phase "applied" or "refused", before and after).

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")

local Items = require(script.Parent.Parent.Data.AdminItems)
local AdminGate = require(script.Parent.Parent.Data.AdminGate)
local BanLogic = require(script.Parent.Parent.Data.BanLogic)
local ItemCases = require(script.Parent.Parent.Data.ItemCases)
local AdminActions = require(script.Parent.Parent.Data.AdminActions)
local AdminAudit = require(script.Parent.Parent.Data.AdminAudit)
local PlayerData = require(script.Parent.Parent.Data.PlayerData)
local StorePort = require(script.Parent.Parent.Data.StorePort)
local Journal = require(script.Parent.Journal)
local PetRegistry = require(script.Parent.PetRegistry)
local Pets = require(script.Parent.Pets)
local Sync = require(script.Parent.Sync)

local Net = require(game:GetService("ReplicatedStorage").Shared.Net)
local AdminInbox = {}

local port: StorePort.Port? = nil
local handled: { string } = {} -- recent message ids (QA)

local function auditPort(): StorePort.Port
	if not port then
		port = if PlayerData.USE_MOCK
			then StorePort.memory(PlayerData.NAMES.admin)
			else StorePort.dataStore(PlayerData.NAMES.admin)
	end
	return port :: StorePort.Port
end

AdminInbox.auditPort = auditPort
function AdminInbox.setPort(p: StorePort.Port?)
	port = p
end

local function count(t: any): number
	local n = 0
	if type(t) == "table" then
		for _ in t do
			n += 1
		end
	end
	return n
end

-- Applies one admin action to a loaded player's profile. Returns the AdminActions-shaped result.
function AdminInbox.apply(
	player: Player,
	profile: any,
	act: any,
	auditId: string?,
	reason: string?,
	system: boolean?
): AdminActions.Result
	local ok, why = AdminActions.validate(act)
	if not ok then
		return { ok = false, why = why, before = nil, after = nil, added = {}, removed = {} }
	end
	if act.k == "petAdd" then
		local n = count(profile.pets)
		local rec = Pets.grant(
			player,
			{ sp = act.sp, sz = math.floor(act.sz * 100 + 0.5) / 100, va = act.va, stars = act.stars or 1, sk = act.sk } :: any,
			"admin",
			nil,
			auditId
		)
		if not rec then
			return {
				ok = false,
				why = "collection full or species not granted",
				before = nil,
				after = nil,
				added = {},
				removed = {},
			}
		end
		if auditId then
			PetRegistry.note(rec, auditId, rec.at, "admin")
		end
		return {
			ok = true,
			why = nil,
			before = { pets = n },
			after = { pets = n + 1, id = rec.id, sp = rec.sp, va = rec.va, sz = rec.sz, stars = rec.stars, sk = rec.sk },
			added = { rec },
			removed = {},
		}
	elseif act.k == "petRemove" then
		local rec = profile.pets[act.uid]
		if type(rec) ~= "table" then
			return {
				ok = false,
				why = "the player has no such pet",
				before = nil,
				after = nil,
				added = {},
				removed = {},
			}
		end
		if Pets.isTradeLocked(player, act.uid) then
			return { ok = false, why = "the pet is in a trade", before = nil, after = nil, added = {}, removed = {} }
		end
		local n = count(profile.pets)
		Pets.remove(player, act.uid)
		if profile.pets[act.uid] ~= nil then
			return { ok = false, why = "not removed", before = nil, after = nil, added = {}, removed = {} }
		end
		if auditId then
			PetRegistry.note(rec, auditId, os.time(), "remove")
		end
		return {
			ok = true,
			why = nil,
			before = { pets = n, id = rec.id, sp = rec.sp, va = rec.va, sz = rec.sz, stars = rec.stars, sk = rec.sk },
			after = { pets = n - 1 },
			added = {},
			removed = { act.uid },
		}
	end
	if act.k == "item" then
		local Trade = require(script.Parent.Trade)
		local Vouchers = require(script.Parent.Vouchers)
		local session = Trade.sessionOf(player)
		if Trade.isResolving(player) or (session and session.state == "committing") or Vouchers.isSaving(player) then
			return { ok = false, why = "item settlement pending", before = nil, after = nil, added = {}, removed = {} }
		end
	end
	local res = AdminActions.apply(profile, act, {
		system = system,
		offered = function(key: string)
			return require(script.Parent.Vouchers).offered(player, key)
		end,
		now = os.time(),
		reason = reason,
		auditId = auditId,
		newId = function(): string
			return HttpService:GenerateGUID(false)
		end,
		locked = function(uid: string): boolean
			return Pets.isTradeLocked(player, uid)
		end,
	})
	if res.ok then
		if act.k == "item" then
			local kind, fields = Items.event(act, auditId or "admin")
			Journal.log(player, kind, fields)
		elseif act.k == "warn" then
			Net.event("Notify"):FireClient(player, "liveOps", { text = reason })
		elseif act.k == "freeze" then
			local Trade = require(script.Parent.Trade)
			if
				act.on
				and (
					act.scope ~= "item"
					or (act.origin == "paid" and require(script.Parent.Vouchers).offered(player, act.sku) > 0)
				)
			then
				Trade.reviewLock(player, if act.scope == "pet" then act.uid else nil)
			end
			if act.scope == "pet" then
				Sync.petUpdated(player, profile.pets[act.uid])
			else
				Trade.refreshReview(player)
			end
		end
		if act.k == "coins" and res.before then
			local delta = profile.coins - (res.before :: any).coins
			if delta ~= 0 then
				Journal.coins(
					player,
					if delta > 0 then "source" else "sink",
					math.abs(delta),
					"Admin",
					"adjust",
					profile.coins
				)
			end
		end
		Sync.markDirty(player)
	end
	return res
end

-- No release is routed. A lock in flight follows the committed uid. Leave the
-- original message unacknowledged if the session ends or delivery fails.
local function routeReview(player: Player, profile: any, message: any, processed: () -> ()): boolean
	local act = message.act
	if
		type(act) ~= "table"
		or act.k ~= "freeze"
		or (act.scope ~= "item" and (act.scope ~= "pet" or act.on ~= true))
		or not AdminActions.validate(act)
	then
		return false
	end
	local Trade = require(script.Parent.Trade)
	while
		(profile.pendingTrade and profile.pendingTrade ~= "")
		or Trade.isResolving(player)
		or (Trade.sessionOf(player) and (Trade.sessionOf(player) :: any).state == "committing")
	do
		task.wait(0.1)
		if PlayerData.get(player) ~= profile then
			return true
		end
	end
	if act.scope == "item" or profile.pets[act.uid] then
		return false
	end
	for _, entry in profile.tradeHistory or {} do
		for _, card in entry.gave or {} do
			if card.id == act.uid and type(entry.with) == "number" and entry.with ~= player.UserId then
				local nextMessage = table.clone(message)
				nextMessage.hops = (message.hops or 0) + 1
				if nextMessage.hops > 8 then
					return false
				end
				if PlayerData.sendReview(entry.with, nextMessage) then
					processed()
				end
				return true
			end
		end
	end
	return false
end

-- The PlayerData message handler.
local function onlineRecovery(player: Player, profile: any, m: any, processed: () -> ())
	if PlayerData.USE_MOCK then
		processed()
		return
	end
	local inbox = require(script.Parent.Parent.Data.RecoveryInbox)
	local Trade = require(script.Parent.Trade)
	local Vouchers = require(script.Parent.Vouchers)
	local status, step = inbox.receive({
		channel = PlayerData.CHANNEL,
		security = StorePort.dataStore(PlayerData.NAMES.security),
		admin = auditPort(),
		staff = StorePort.dataStore(PlayerData.NAMES.staff),
		current = function()
			return if PlayerData.get(player) == profile then profile else nil
		end,
		busy = function()
			return Trade.isBusy(player) or Vouchers.isSaving(player)
		end,
		apply = function(d: any, s: any, work: any)
			local op = s.op
			if op.k == "petRemove" then
				if Pets.isTradeLocked(player, op.uid) then
					return false
				end
				Pets.remove(player, op.uid)
				return d.pets[op.uid] == nil
			elseif op.k == "unfreeze" then
				return AdminInbox.apply(player, d, {
					k = "freeze",
					on = false,
					scope = if op.uid then "pet" else "account",
					uid = op.uid,
					caseId = s.caseId,
				}, m.id, m.reason).ok
			elseif op.k == "coinsClaw" then
				local amount = d.coins - work.coins
				d.coins = work.coins
				if amount > 0 then
					Journal.coins(player, "sink", amount, "Admin", "recovery", d.coins)
				end
			elseif Items.isCase(op) then
				if op.excess then
					d.sec.items = work.sec.items
					d.sec.itemDelta = work.sec.itemDelta
				end
				d.voucherStats = work.voucherStats
				d.earnedStats = work.earnedStats
				d.vouchers = work.vouchers
				d.voucherHolds = work.voucherHolds
				d.earnedItems = work.earnedItems
			else
				return false
			end
			Sync.markDirty(player)
			return true
		end,
	}, player.UserId, m)
	if status == "offline" then
		return
	end
	processed()
	if status == "duplicate" then
		return
	end
	if status == "applied" then
		local ok = PlayerData.saveConfirmed(player, 15, function(saved: any)
			return saved.sec and saved.sec.recoveries and saved.sec.recoveries[m.id] == true
		end)
		if not ok then
			return
		end
	end
	if step and Items.isCase(step.op) and not Items.journalCase(Journal.port(), step, os.time()) then
		warn("[AdminInbox] Recovery item journal pending", step.key)
		return
	end
	AdminAudit.append(auditPort(), {
		id = if step then step.key else m.id,
		phase = if step then "applied" else "refused",
		at = os.time(),
		by = m.by,
		target = player.UserId,
		act = { k = if step then step.op.k else "recovery", caseId = m.caseId },
		reason = m.reason,
		ch = PlayerData.CHANNEL,
		note = status,
		before = if step then step.view.before else nil,
		after = if step then step.view.after else nil,
	})
end
local reviewPort: StorePort.Port? = nil
local function reviews(): StorePort.Port
	if not reviewPort then
		reviewPort = if PlayerData.USE_MOCK
			then StorePort.memory(PlayerData.NAMES.security)
			else StorePort.dataStore(PlayerData.NAMES.security)
	end
	return reviewPort :: StorePort.Port
end

local flushing: { [Player]: any } = {}
local function drain(player: Player, profile: any)
	if not profile.sec or not profile.sec.pendingDebit or flushing[player] == profile then
		return
	end
	flushing[player] = profile
	while PlayerData.get(player) == profile and profile.sec.pendingDebit do
		local ok, done = pcall(ItemCases.flush, profile.sec, reviews(), auditPort(), function(id: string)
			return PlayerData.saveConfirmed(player, 15, function(saved: any)
				local pending = saved.sec and saved.sec.pendingDebit
				return pending and pending.entry.id == id or false
			end)
		end)
		if ok and done then
			if PlayerData.get(player) == profile then
				PlayerData.save(player)
			end
			break
		end
		warn("[AdminInbox] paid debit pending retry", player.UserId)
		task.wait(30)
	end
	if flushing[player] == profile then
		flushing[player] = nil
	end
end
local function onMessage(player: Player, profile: any, message: any, processed: () -> ())
	if type(message) == "table" and message.kind == "kick" then
		-- Consume expired deliveries. A reconnect must never inherit a kick.
		local valid = message.ch == PlayerData.CHANNEL
			and message.target == player.UserId
			and type(message.id) == "string"
			and #message.id > 0
			and #message.id <= 48
			and AdminGate.userId(message.by) ~= nil
			and AdminGate.reasonOk(message.reason)
			and type(message.job) == "string"
			and message.job ~= ""
			and type(message.load) == "number"
			and message.load > 0
			and message.load % 1 == 0
		processed()
		if not valid then
			return
		end
		local current = player.Parent == Players
			and message.job == game.JobId
			and message.load == PlayerData.sessionLoadCount(player)
		if current then
			Journal.log(player, "admin", { act = "kicked", a = message.id, by = message.by })
			player:Kick(BanLogic.KICK_MESSAGE)
		end
		AdminAudit.append(auditPort(), {
			id = message.id,
			phase = if current then "applied" else "refused",
			note = if current then nil else "session changed",
			at = os.time(),
			by = message.by,
			target = player.UserId,
			act = { k = "kick" },
			reason = message.reason,
			ch = PlayerData.CHANNEL,
		})
		return
	end
	if
		type(message) == "table"
		and message.kind == "recovery"
		and message.ch == PlayerData.CHANNEL
		and type(message.id) == "string"
	then
		onlineRecovery(player, profile, message, processed)
		return
	end
	if type(message) ~= "table" or message.kind ~= "admin" or type(message.id) ~= "string" then
		warn(`[AdminInbox] {player.Name}: unknown profile message dropped`)
		processed()
		return
	end
	local id = string.sub(message.id, 1, 48)
	if message.ch ~= PlayerData.CHANNEL then
		warn(`[AdminInbox] {player.Name}: message {id} for channel {tostring(message.ch)} dropped`)
		processed()
		return
	end
	local act = if type(message.act) == "table" then message.act else {}
	local paid = act.k == "item" and act.origin == "paid" and type(act.delta) == "number" and act.delta < 0
	local permit = nil
	if paid then
		permit = ItemCases.prepare(reviews(), auditPort(), player.UserId, message)
		if PlayerData.get(player) ~= profile then
			return
		end
		if profile.sec.pendingDebit then
			permit = nil
		end
	end
	local isReview = type(message.act) == "table" and message.act.k == "freeze"
	if isReview or (type(message.act) == "table" and message.act.k == "item") then
		if routeReview(player, profile, message, processed) then
			return
		end
		local sec = profile.sec
		if type(sec.reviewIds) ~= "table" then
			sec.reviewIds = {}
		end
		if table.find(sec.reviewIds, id) then
			processed()
			return
		end
		table.insert(sec.reviewIds, id)
		if #sec.reviewIds > 64 then
			table.remove(sec.reviewIds, 1)
		end
	end
	local ok, res = pcall(function()
		if paid and not permit then
			error("paid review busy or unavailable", 0)
		end
		return AdminInbox.apply(player, profile, message.act, id, message.reason, message.by == 0)
	end)
	local result: AdminActions.Result = if ok
		then res
		else { ok = false, why = `error: {res}`, before = nil, after = nil, added = {}, removed = {} }
	local entry: AdminAudit.Entry = {
		id = id,
		phase = if result.ok then "applied" else "refused",
		at = os.time(),
		by = if type(message.by) == "number" then message.by else 0,
		byName = if type(message.byName) == "string" then message.byName else nil,
		target = player.UserId,
		act = act,
		reason = if type(message.reason) == "string" then message.reason else nil,
		before = result.before,
		after = result.after,
		ch = PlayerData.CHANNEL,
		note = result.why,
		job = string.sub(game.JobId, 1, 40),
	}
	if paid and result.ok then
		profile.sec.pendingDebit = { entry = entry, permit = permit }
	end
	processed()
	PlayerData.save(player)
	table.insert(handled, id)
	while #handled > 20 do
		table.remove(handled, 1)
	end
	print(
		`[AdminInbox] {player.Name}: {tostring(act.k)} {if result.ok
			then "applied"
			else "refused: " .. tostring(result.why)} ({id})`
	)
	Journal.log(player, "admin", {
		a = id,
		act = act.k,
		by = message.by,
		ok = result.ok,
		why = result.why,
		before = result.before,
		after = result.after,
	})
	if paid and result.ok then
		task.spawn(drain, player, profile)
	else
		task.spawn(AdminAudit.append, auditPort(), entry)
	end
end

function AdminInbox.reviewHolder(userId: number, code: string, caseId: string, uid: string?, untilAt: number?)
	local message = {
		kind = "admin",
		ch = PlayerData.CHANNEL,
		id = HttpService:GenerateGUID(false),
		by = 0,
		byName = "System",
		reason = "Automatic review | " .. code,
		at = os.time(),
		act = {
			k = "freeze",
			scope = if uid then "pet" else "account",
			uid = uid,
			on = true,
			code = code,
			untilAt = untilAt,
			caseId = caseId,
		},
	}
	local player = Players:GetPlayerByUserId(userId)
	local profile: any = if player then PlayerData.get(player) else nil
	if player and profile and (not uid or (profile.pets[uid] and not Pets.isTradeLocked(player, uid))) then
		onMessage(player, profile, message, function() end)
	else
		task.spawn(function()
			PlayerData.sendReview(userId, message)
		end)
	end
end

local function noteRepairs(player: Player, profile: any)
	for uid, rec in profile.pets do
		if type(rec.fz) == "table" and rec.fz.r == "invalid" and not rec.fz.c then
			local id = HttpService:GenerateGUID(false)
			rec.fz.c = id
			local at = rec.fz.at
			Journal.log(
				player,
				"admin",
				{ a = id, act = "freeze", by = 0, ok = true, after = { id = uid, lock = rec.fz } }
			)
			task.spawn(function()
				AdminAudit.append(auditPort(), {
					id = id,
					phase = "applied",
					at = at,
					by = 0,
					byName = "System",
					target = player.UserId,
					act = { k = "freeze", scope = "pet", uid = uid, on = true, caseId = id, code = "invalid" },
					reason = "Invalid pet repaired during load",
					ch = PlayerData.CHANNEL,
					job = string.sub(game.JobId, 1, 40),
				})
			end)
		end
	end
end

function AdminInbox.start()
	PlayerData.onLoaded(noteRepairs)
	PlayerData.onLoaded(drain)
	local Suspicion = require(script.Parent.Suspicion)
	local incident = require(script.Parent.Parent.Data.PetReg).incidents(512)
	PetRegistry.onConflict(function(receiver, other, uid, tradeId, audit)
		local entry, fresh, newHolder = incident(tradeId, uid, receiver, other)
		if entry.caseId then
			if newHolder and other then
				AdminInbox.reviewHolder(other, "pet.dupe", entry.caseId, uid)
			end
			if audit then
				audit(entry.caseId)
			end
			return
		end
		if audit then
			entry.audit = audit
		end
		if not fresh then
			return
		end
		-- Both observers share one resolution, even across a slow initial read
		-- or a departure. The hard listener handles the receiver once.
		local function resolve(result: any)
			if not Suspicion.enforcing() then
				return
			end
			local caseId = if result and result.caseId then result.caseId else tradeId
			entry.caseId = caseId
			for holder in entry.holders do
				if holder ~= receiver or not result then
					task.defer(AdminInbox.reviewHolder, holder, "pet.dupe", caseId, uid)
				end
			end
			if entry.audit then
				task.defer(entry.audit, caseId)
				entry.audit = nil
			end
		end
		local player = Players:GetPlayerByUserId(receiver)
		if not player then
			resolve(nil)
			return
		end
		local ready, status = Suspicion.signal(player, "pet.dupe", { ref = uid }, resolve)
		if status ~= "queued" then
			resolve(ready)
		end
	end)
	Suspicion.onHard(function(player, code, caseId, ref)
		AdminInbox.reviewHolder(player.UserId, code, caseId, if code == "pet.dupe" then ref else nil)
	end)
	Suspicion.onTier(function(player, tier, result)
		if tier ~= "review" and tier ~= "restrict" then
			return
		end
		local profile = PlayerData.get(player)
		if not profile then
			return
		end
		local id = HttpService:GenerateGUID(false)
		onMessage(player, profile, {
			kind = "admin",
			ch = PlayerData.CHANNEL,
			id = id,
			by = 0,
			byName = "System",
			at = os.time(),
			act = { k = "warn" },
			reason = "Unusual activity detected. Please follow the game rules.",
		}, function() end)
		if tier == "restrict" and Suspicion.config().autoRestrict then
			AdminInbox.reviewHolder(player.UserId, "tier.restrict", result.caseId or id, nil, os.time() + 72 * 3600)
		end
	end)
	PlayerData.setMessageHandler(onMessage)
	local QA = require(script.Parent.QA) :: any
	QA.register(
		"adminInbox",
		"adminInbox [userId] [k] [...]: apply an admin action to a Studio player as a message would (Studio, allowlist)",
		function(userId: any, k: any, a: any, b: any, c: any): any
			local p = if type(userId) == "number" then Players:GetPlayerByUserId(userId) else Players:GetPlayers()[1]
			local profile = if p then PlayerData.get(p) else nil
			if not p or not profile or not QA.allowed(true, p.UserId) then
				return "no allowed player"
			end
			if k == nil then
				return handled
			end
			PlayerData.markQA(p)
			local act: { [string]: any } = { k = k }
			if k == "coins" then
				act.delta = a
			elseif k == "heater" then
				act.tier = a
			elseif k == "petAdd" then
				act.sp, act.va, act.sz = a, b or "normal", c or 1
			elseif k == "petRemove" then
				act.uid = a
			elseif k == "boost" then
				act.b, act.minutes = a, b
			end
			return AdminInbox.apply(p, profile, act)
		end
	)
end

return AdminInbox
