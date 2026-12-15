--!strict
-- The admin console's `kill` write (spec rev 166, SAFE-05; ADM-04 preview and confirm). Pause or resume one
-- kill switch for every server or one JobId, optionally until an end time. Data/KillStore writes the record,
-- then the MemoryStore mirror, then pings; Logic/KillLogic validates (never CoinPack or receipts, a reason of
-- 5-200 characters at the commit, an end in the future, at most 30 days).
--
-- Codex test review S5-M2: an omitted field takes its default (scope nil or "" = every server, minutes nil =
-- until resumed); a field that is present but malformed is refused, never replaced by a default. The commit
-- applies the stored preview only (Handler passes the payload the preview returned, never the request's
-- fields). Writer registers it; tests/KillAdmin.spec drives it through admin/server/Handler offline.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local KillStore = require(ServerScriptService.GameData.KillStore)
local StorePort = require(ServerScriptService.GameData.StorePort)
local KillSwitches = require(ReplicatedStorage.Shared.Config.KillSwitches)
local KillLogic = require(ReplicatedStorage.Shared.Logic.KillLogic)

local KillKind = {}

KillKind.MINUTES_MIN = 1
KillKind.MINUTES_MAX = KillSwitches.MAX_SECONDS // 60 -- 43200 (30 days)

export type Admin = { userId: number, name: string, channel: string }
-- The parts of an admin channel (admin/server/Channels) this write uses.
export type Channel = {
	liveOps: StorePort.Port,
	killMirror: KillStore.Mirror,
	publish: (data: { [string]: any }) -> (boolean, string?),
}
export type Deps = {
	audit: (ch: any, admin: Admin, entry: { [string]: any }) -> (),
	newId: () -> string,
	now: () -> number,
}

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

-- The change an admin's form asks for at `now` (reason not typed yet), or (nil, why).
function KillKind.change(adminId: number, args: any, now: number): (any?, string?)
	if type(args) ~= "table" then
		return nil, "change"
	end
	local scope = args.scope
	if scope == nil or scope == "" then
		scope = KillSwitches.SCOPE_ALL
	elseif type(scope) ~= "string" then
		return nil, "scope: all or a server's JobId"
	end
	local untilAt: number? = nil
	local minutes = args.minutes
	if minutes ~= nil then
		if
			type(minutes) ~= "number"
			or minutes ~= minutes
			or minutes < KillKind.MINUTES_MIN
			or minutes > KillKind.MINUTES_MAX
		then
			return nil, `minutes: {KillKind.MINUTES_MIN} to {KillKind.MINUTES_MAX} (blank: until resumed)`
		end
		untilAt = now + math.floor(minutes * 60)
	end
	local change = { id = args.id, on = args.on, scope = scope, untilAt = untilAt, by = adminId, reason = nil }
	local ok, why = KillLogic.validate(change, now, false)
	if not ok then
		return nil, why
	end
	return change, nil
end

function KillKind.new(deps: Deps)
	return {
		-- `channel`: an admin/server/Channels channel (typed loosely so the Writer's Kind accepts this function)
		preview = function(admin: Admin, channel: any, args: any): (any?, any?, string?)
			local ch: Channel = channel
			local now = deps.now()
			local change, why = KillKind.change(admin.userId, args, now)
			if not change then
				return nil, nil, why
			end
			local read, value = ch.liveOps.get(KillSwitches.KEY)
			if not read then
				return nil, nil, "kill switch record read failed"
			end
			local record, bad = KillLogic.parse(value)
			if not record then
				return nil, nil, `the stored kill switch record is unreadable ({bad})`
			end
			local s = KillSwitches.byId[change.id]
			return change,
				{
					switch = s.label,
					id = s.id,
					now = record.sw[s.id],
					change = { on = change.on, scope = change.scope, untilAt = change.untilAt },
					failClosed = s.failClosed,
					note = (
						if change.scope == KillSwitches.SCOPE_ALL
							then "Every server of this channel"
							else `Only server {change.scope}`
					)
						.. ": within about 3 s with the ping, 10 s at most from the mirror."
						.. (if change.on and s.kind == "source" then " Paused Coins are withheld and logged." else "")
						.. (if s.silent then " Silent: players are not told." else ""),
				},
				nil
		end,
		-- `payload`: the change the preview returned (stored with the token), never the request.
		commit = function(admin: Admin, channel: any, payload: any, reason: string): (any?, string?)
			local ch: Channel = channel
			local change = deepCopy(payload)
			change.reason = reason
			change.by = admin.userId
			local now = deps.now()
			if change.untilAt ~= nil and change.untilAt <= now then
				return nil, "the end time passed since the preview: preview again"
			end
			local id = deps.newId()
			local result = KillStore.write(ch.liveOps, ch.killMirror, ch.publish, change, now)
			local act: { [string]: any } =
				{ k = "kill", id = change.id, on = change.on, scope = change.scope, untilAt = change.untilAt }
			if result.why then
				deps.audit(ch, admin, { id = id, phase = "refused", act = act, reason = reason, note = result.why })
				return nil, result.why
			end
			local record = result.record :: KillLogic.Record
			act.rev = record.rev
			deps.audit(ch, admin, {
				id = id,
				phase = "done",
				act = act,
				reason = reason,
				before = result.before,
				after = record.sw[change.id],
				note = result.note,
			})
			return { id = id, rev = record.rev, mirrored = result.mirrored, pinged = result.pinged, note = result.note },
				nil
		end,
	}
end

return KillKind
