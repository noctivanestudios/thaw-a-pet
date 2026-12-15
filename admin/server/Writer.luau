--!strict
-- The admin console's writes (spec rev 164, ADM-02..ADM-06, OPS-01..OPS-05). Each kind has a `preview`
-- (validated, shows what would change, writes nothing) and a `commit` (re-validated, with the admin's typed
-- reason). Writes are session-safe: a profile change is a ProfileStore message that the server holding the
-- player's session applies (Systems/AdminInbox; at the next join when the player is offline), bans and
-- live-ops are their own records, and trade reverts and rollbacks lock the profiles first (Locked). Every
-- commit appends to the admin audit log; live-ops and bans also ping the game servers.

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local TextService = game:GetService("TextService")

local GameData = ServerScriptService.GameData
local AdminActions = require(GameData.AdminActions)
local Items = require(GameData.AdminItems)
local AdminAudit = require(GameData.AdminAudit)
local AdminGate = require(GameData.AdminGate)
local StaffKind = require(script.Parent.StaffKind)
local BanLogic = require(GameData.BanLogic)
local Sanctions = require(GameData.Sanctions)
local Stores = require(GameData.Stores)
local LiveOpsLogic = require(ReplicatedStorage.Shared.Logic.LiveOpsLogic)
local StatLogic = require(ReplicatedStorage.Shared.Logic.StatLogic)
local Modifiers = require(ReplicatedStorage.Shared.Config.Modifiers)
local Channels = require(script.Parent.Channels)
local KillKind = require(script.Parent.KillKind)
local Reader = require(script.Parent.Reader)

local Writer = {}

type Channel = Channels.Channel
export type Admin = { userId: number, name: string, channel: string }
export type Kind = {
	preview: (admin: Admin, ch: Channel, args: any) -> (any?, any?, string?), -- (payload, view) or (nil, view?, err)
	commit: (admin: Admin, ch: Channel, payload: any, reason: string) -> (any?, string?),
}

local kinds: { [string]: Kind } = {}

function Writer.newId(): string
	return HttpService:GenerateGUID(false)
end

local function deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local out = {}
	for k, v in value do
		out[k] = deepCopy(v)
	end
	return out
end
Writer.deepCopy = deepCopy

-- Previewed operations contain primitives and bounded argument tables.
local function sameFields(a: any, b: any): boolean
	if type(a) ~= "table" or type(b) ~= "table" then
		return a == b
	end
	for k, v in a do
		if not sameFields(v, b[k]) then
			return false
		end
	end
	for k in b do
		if a[k] == nil then
			return false
		end
	end
	return true
end

-- Appends one audit entry (feed, and the target's log). Never throws.
function Writer.audit(ch: Channel, admin: Admin, entry: { [string]: any }): boolean
	local full: AdminAudit.Entry = {
		id = entry.id,
		phase = entry.phase,
		at = os.time(),
		by = admin.userId,
		byName = admin.name,
		target = entry.target,
		act = entry.act or {},
		reason = entry.reason,
		before = entry.before,
		after = entry.after,
		ch = ch.id,
		note = entry.note,
		via = "place",
		job = string.sub(game.JobId, 1, 40),
	}
	local ok, err = pcall(AdminAudit.append, ch.admin, full)
	if not ok or err ~= true then
		warn(`[Admin] audit append failed for {entry.id}: {if ok then "store" else err}`)
		return false
	end
	return true
end

-- Text the players will read, filtered for broadcast under the admin's account (TextService; the same
-- rule as player text). nil when the filter is unavailable: nothing unfiltered is ever stored.
function Writer.filter(text: string, userId: number): string?
	local ok, out = pcall(function(): string
		local result = TextService:FilterStringAsync(text, userId, Enum.TextFilterContext.PublicChat)
		return result:GetNonChatStringForBroadcastAsync()
	end)
	if not ok then
		warn(`[Admin] text filter failed: {out}`)
		return nil
	end
	return out
end

-- One admin action on a profile -------------------------------------------------------------------------

kinds.act = {
	preview = function(_admin, ch, args)
		local target = AdminGate.userId(args.target)
		if not target then
			return nil, nil, "target UserId"
		end
		local act = args.act
		local valid, why = AdminActions.validate(act)
		if not valid then
			return nil, nil, why
		end
		local prof, err = Reader.view(ch, target)
		if err then
			return nil, nil, err
		end
		if prof == nil then
			return nil, nil, "this player has no save on this channel"
		end
		if act.k == "freeze" and act.scope == "item" and not act.on then
			act = table.clone(act)
			act.reviewSnapshot = Items.reviewSnapshot(prof.Data, act)
			if not act.reviewSnapshot then
				return nil, nil, "no review lock"
			end
		end
		local trial = deepCopy(prof.Data)
		local res = AdminActions.apply(trial, act, {
			now = os.time(),
			newId = Writer.newId,
			preview = true,
			locked = nil,
		})
		if not res.ok then
			return nil, nil, res.why
		end
		local session = Reader.sessionOf(prof)
		return { target = target, act = act },
			{
				target = target,
				label = AdminActions.kinds()[act.k],
				before = res.before,
				after = res.after,
				online = session ~= nil,
				session = session,
				note = if session
					then "The player's server applies it within seconds (ProfileStore message)."
					else "Applies when the player next joins (ProfileStore message).",
			},
			nil
	end,
	commit = function(admin, ch, payload, reason)
		local valid, why = AdminActions.validate(payload.act)
		if not valid then
			return nil, why
		end
		local id = Writer.newId()
		local message = {
			kind = "admin",
			id = id,
			ch = ch.id,
			act = payload.act,
			by = admin.userId,
			byName = admin.name,
			reason = reason,
			at = os.time(),
		}
		local ok, err = pcall(function()
			assert(ch.profiles:MessageAsync(Stores.profileKey(payload.target), message), "message rejected")
		end)
		if not ok then
			Writer.audit(ch, admin, {
				id = id,
				phase = "failed",
				target = payload.target,
				act = payload.act,
				reason = reason,
				note = tostring(err),
			})
			return nil, `message failed: {err}`
		end
		Writer.audit(
			ch,
			admin,
			{ id = id, phase = "queued", target = payload.target, act = payload.act, reason = reason }
		)
		return { id = id, queued = true }, nil
	end,
}

-- Bans and kicks ------------------------------------------------------------------------------------------------

local function banPreview(what: string)
	return function(_admin: Admin, ch: Channel, args: any): (any?, any?, string?)
		local target = AdminGate.userId(args.target)
		if not target then
			return nil, nil, "target UserId"
		end
		local seconds = 0
		if what == "ban" then
			local s = AdminGate.int(args.seconds, 0, 30 * 86400)
			if s == nil then
				return nil, nil, "duration: 0 (until unbanned) or seconds up to 30 days"
			end
			seconds = s
		end
		local ok, old = ch.bans.get(BanLogic.key(target))
		if not ok then
			return nil, nil, "ban read failed"
		end
		local now = os.time()
		if what == "unban" and not BanLogic.banned(old, now) then
			return nil, nil, "this player is not banned"
		end
		local prof = Reader.view(ch, target)
		return { target = target, seconds = seconds },
			{
				target = target,
				banned = BanLogic.banned(old, now),
				current = old,
				untilAt = if what == "ban" then (if seconds == 0 then 0 else now + seconds) else nil,
				online = Reader.sessionOf(prof) ~= nil,
				note = if what == "ban"
					then "Kicks the player from every server now (ping) and at every join."
					else "The player can join again.",
			},
			nil
	end
end

local function banCommit(what: string)
	return function(admin: Admin, ch: Channel, payload: any, reason: string): (any?, string?)
		local id = Writer.newId()
		local now = os.time()
		local snap, why =
			Sanctions.record(ch.bans, payload.target, admin.userId, reason, payload.seconds, now, id, what == "unban")
		if not snap then
			return nil, why
		end
		local before, after = snap.before, snap.after
		local pinged = ch.publish({ t = what, u = payload.target })
		Writer.audit(ch, admin, {
			id = id,
			phase = "done",
			target = payload.target,
			act = { k = what, seconds = payload.seconds },
			reason = reason,
			before = before,
			after = after,
			note = if pinged then nil else "ping failed: servers apply it at the next check",
		})
		return { id = id, pinged = pinged }, nil
	end
end

kinds.confirmCase = require(script.Parent.CaseKind).new(os.time, Writer.newId)
kinds.staff = StaffKind.new(Writer.newId, os.time)
kinds.ban = { preview = banPreview("ban"), commit = banCommit("ban") }
kinds.unban = { preview = banPreview("unban"), commit = banCommit("unban") }

-- SessionLoadCount changes even on a rejoin to the very same server.
local function kickSession(ch: Channel, target: number): (any?, string?)
	local profile, err = Reader.view(ch, target)
	local session = Reader.sessionOf(profile)
	local load = profile and profile.SessionLoadCount
	if
		not session
		or type(session.job) ~= "string"
		or session.job == ""
		or type(load) ~= "number"
		or load <= 0
		or load % 1 ~= 0
		or load >= 2 ^ 53
	then
		return nil, err or "no active session"
	end
	return { target = target, job = session.job, load = load }, nil
end

kinds.kick = {
	preview = function(_admin, ch, args)
		local target = AdminGate.userId(args.target)
		if not target then
			return nil, nil, "target UserId"
		end
		local session, err = kickSession(ch, target)
		if not session then
			return nil, nil, err
		end
		return session,
			{
				target = target,
				online = true,
				session = { job = session.job },
				note = "Ends this session only. The player can rejoin.",
			},
			nil
	end,
	commit = function(admin, ch, payload, reason)
		local current, issue = kickSession(ch, payload.target)
		if not current or current.load ~= payload.load or current.job ~= payload.job then
			return nil, issue or "session changed"
		end
		local id = Writer.newId()
		local ok, sent = pcall(function()
			return ch.profiles:MessageAsync(Stores.profileKey(payload.target), {
				kind = "kick",
				id = id,
				ch = ch.id,
				target = payload.target,
				job = payload.job,
				load = payload.load,
				by = admin.userId,
				reason = reason,
			})
		end)
		local delivered = ok and sent == true
		Writer.audit(ch, admin, {
			id = id,
			phase = if delivered then "queued" else "failed",
			target = payload.target,
			act = { k = "kick" },
			reason = reason,
		})
		if not delivered then
			return nil, "kick delivery unavailable"
		end
		return { id = id, queued = true }, nil
	end,
}

-- Live-ops ------------------------------------------------------------------------------------------------------

-- The largest value of a stat with every personal and event boost a player can hold, without and with the
-- live boost (the stat caps clamp both).
local ALL_FLAGS = {
	doubleHeat = true,
	heatRush = true,
	doubleCoins = true,
	festival = true,
	incomeRush = true,
	coreWarmth = true,
	warm = true,
}

local function impact(op: LiveOpsLogic.Op): { [string]: any }?
	if op.kind ~= "boost" or not op.boost then
		return nil
	end
	local spec = LiveOpsLogic.BOOSTS[op.boost]
	local mods = LiveOpsLogic.modifiers({
		[op.boost] = { kind = op.boost, mult = op.mult or 1, endsAt = op.start + op.seconds, id = op.id },
	})
	local stat: any = spec.stat
	local without = table.clone(ALL_FLAGS) :: any
	local with = table.clone(ALL_FLAGS) :: any
	with.live = mods
	return {
		stat = spec.stat,
		alone = StatLogic.compute(stat, 1, { live = mods }),
		maxBefore = StatLogic.compute(stat, 1, without),
		maxWith = StatLogic.compute(stat, 1, with),
		cap = Modifiers.caps[spec.stat],
	}
end

-- args: { kind, boost?, mult?, seconds?, start? (os.time, default now), rep?, untilAt?, name?, event?,
-- args?, override?, text?, job? }
kinds.opAdd = {
	preview = function(admin, ch, args)
		local now = os.time()
		local op, why = LiveOpsLogic.prepare(args, Writer.newId(), admin.userId, now, Writer.filter)
		if not op then
			return nil, nil, why
		end
		op.byName = admin.name
		local ok, value = ch.liveOps.get(LiveOpsLogic.KEY)
		if not ok then
			return nil, nil, "live-ops read failed"
		end
		local trial, addWhy = LiveOpsLogic.add(value, op, now)
		if not trial then
			return nil, nil, addWhy
		end
		local _, from, to = LiveOpsLogic.windowAt(op, op.start)
		local event = LiveOpsLogic.EVENTS[op.event or ""]
		-- Preview payload stays on the server. Preserve the distinction between
		-- "now" and an absolute time even when both initially coincide.
		local pending: any = deepCopy(op)
		pending.immediate = args.start == nil
		return pending,
			{
				op = op,
				filtered = op.text,
				name = op.name,
				window = { from or op.start, to or (op.start + op.seconds) },
				impact = impact(op),
				override = op.override and event ~= nil and event.override,
				note = (if op.job then `Only server {op.job}.` else "Every server of this channel.")
					.. (if pending.immediate then " Starts on confirmation." else ""),
			},
			nil
	end,
	commit = function(admin, ch, payload, reason)
		local op = deepCopy(payload)
		op.reason = reason
		local immediate = op.immediate == true
		op.immediate = nil
		local why: string? = nil
		local rev: number? = nil
		local attempted = false
		local wrote = ch.liveOps.update(LiveOpsLogic.KEY, function(old: any): any
			local now = os.time()
			-- An acknowledgement can be lost after a successful UpdateAsync. Recover
			-- the actual start before recomputing it or rejecting an expired window.
			if attempted then
				local record, issue = LiveOpsLogic.read(old)
				if issue then
					why = issue
					return nil
				end
				for _, saved in record.ops do
					if saved.id == op.id then
						local copy: any = table.clone(saved)
						copy.cancelled = nil
						copy.cancelledBy = nil
						if not sameFields(copy, op) then
							why = "live-ops id conflict"
							return nil
						end
						why = nil
						rev = record.rev
						return nil
					end
				end
			end
			if immediate then
				op.start = now
			elseif op.start + op.seconds - now < LiveOpsLogic.DELIVERY_MARGIN then
				why = "not enough time left to reach every server: preview again"
				return nil
			end
			local nextRecord, addWhy = LiveOpsLogic.add(old, op, now)
			attempted = nextRecord ~= nil
			why = addWhy
			rev = if nextRecord then nextRecord.rev else nil
			return nextRecord
		end)
		if not wrote or why then
			return nil, why or "live-ops write failed"
		end
		local pinged = ch.publish({ t = "ops", rev = rev })
		Writer.audit(ch, admin, {
			id = op.id,
			phase = "done",
			target = nil,
			act = {
				k = "op",
				kind = op.kind,
				boost = op.boost,
				mult = op.mult,
				event = op.event,
				args = op.args,
				override = op.override,
				text = op.text,
				start = op.start,
				seconds = op.seconds,
				rep = op.rep,
				untilAt = op.untilAt,
				job = op.job,
			},
			reason = reason,
			note = if pinged then nil else "ping failed: servers pick it up within about a minute",
		})
		return { id = op.id, rev = rev, pinged = pinged }, nil
	end,
}

kinds.opCancel = {
	preview = function(_admin, ch, args)
		if type(args.id) ~= "string" or #args.id > 48 then
			return nil, nil, "op id"
		end
		local ok, value = ch.liveOps.get(LiveOpsLogic.KEY)
		if not ok then
			return nil, nil, "live-ops read failed"
		end
		local record, issue = LiveOpsLogic.read(value)
		if issue then
			return nil, nil, issue
		end
		record = LiveOpsLogic.prune(record, os.time())
		for _, op in record.ops do
			if op.id == args.id then
				if op.cancelled then
					return nil, nil, "already cancelled"
				end
				return { id = op.id }, { op = op, status = LiveOpsLogic.status(op, os.time()) }, nil
			end
		end
		return nil, nil, "no such op"
	end,
	commit = function(admin, ch, payload, reason)
		local now = os.time()
		local why = nil
		local wrote = ch.liveOps.update(LiveOpsLogic.KEY, function(old: any): any
			local nextRecord, cancelWhy = LiveOpsLogic.cancel(old, payload.id, admin.userId, now)
			why = cancelWhy
			return nextRecord
		end)
		if not wrote or why then
			return nil, why or "live-ops write failed"
		end
		local pinged = ch.publish({ t = "ops" })
		Writer.audit(ch, admin, {
			id = payload.id,
			phase = "cancelled",
			target = nil,
			act = { k = "opCancel", op = payload.id },
			reason = reason,
		})
		return { id = payload.id, pinged = pinged }, nil
	end,
}

-- Kill switches (spec rev 166, SAFE-05) ------------------------------------------------------------------------

-- args: { id, on, scope? ("all" or a JobId; blank: every server), minutes? (a timed pause) }: admin/server/KillKind
-- (omitted fields default, malformed fields are refused; the commit applies the stored preview only).
kinds.kill = KillKind.new({ audit = Writer.audit, newId = Writer.newId, now = os.time })

function Writer.register(name: string, kind: Kind)
	kinds[name] = kind
end

function Writer.kind(name: string): Kind?
	return kinds[name]
end

return Writer
