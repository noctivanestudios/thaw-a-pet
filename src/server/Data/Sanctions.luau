--!strict
-- SAFE-10. Advice never carries authorization. All account changes require
-- the actor and surface checks and a separate, explicit human confirmation.
local Ban = require(script.Parent.BanLogic)
local Port = require(script.Parent.StorePort)
local S = {}
local steps = { "note", "warn", "restrict72", "restrict7", "hold", "day", "week", "month", "permanent" }
function S.next(previous: string?, automatic: boolean, priorBans: number): string
	local rank = (table.find(steps, previous or "") or 0) + 1
	if priorBans > 0 then
		rank = math.max(rank, 6 + priorBans)
	end
	return steps[math.min(rank, if automatic then 3 else #steps)]
end
-- Use a numeric case reference and a closed reason vocabulary. Never copy
-- the operator's text, a username or a display name into a platform note.
local codes = { review = true, duplicate = true, trade = true, economy = true }
function S.config(users: { number }, duration: number, caseId: string, code: string, appeal: string): any
	if
		type(users) ~= "table"
		or #users == 0
		or #users > 50
		or type(duration) ~= "number"
		or duration % 1 ~= 0
		or (duration ~= -1 and (duration < 1 or duration > 30 * 86400))
	then
		return nil
	end
	if type(caseId) ~= "string" or #caseId > 24 or not string.match(caseId, "^c%d+$") or not (codes :: any)[code] then
		return nil
	end
	if type(appeal) ~= "string" or not string.find(appeal, "%S") or not utf8.len(appeal) then
		return nil
	end
	local message = "You broke the experience rules. Appeal through " .. appeal
	if #message > 200 then -- the shared fallback record is limited to 200 bytes
		return nil
	end
	local seen: { [number]: boolean } = {}
	local ids = {}
	for i, uid in users do
		if
			type(i) ~= "number"
			or i % 1 ~= 0
			or i < 1
			or i > #users
			or type(uid) ~= "number"
			or uid % 1 ~= 0
			or uid <= 0
			or uid >= 2 ^ 53
			or seen[uid]
		then
			return nil
		end
		seen[uid] = true
		table.insert(ids, uid)
	end
	if #ids ~= #users then
		return nil
	end
	return {
		UserIds = ids,
		Duration = duration,
		ApplyToUniverse = true,
		ExcludeAltAccounts = true,
		ApplyDeviceBlock = false,
		DisplayReason = message,
		PrivateReason = caseId .. " | " .. code,
	}
end

-- Acknowledgement loss must not append a second entry, shorten an active
-- ban, or reapply it over a subsequent unban. Both servers call this writer.
function S.record(
	port: Port.Port,
	uid: number,
	actor: number,
	reason: string,
	seconds: number,
	now: number,
	request: string,
	lift: boolean,
	refuseOverlap: boolean?
): (any?, string?)
	if type(seconds) ~= "number" or seconds % 1 ~= 0 or seconds < 0 or seconds > 2592000 then
		return nil, "duration"
	end
	local issue: string? = nil
	local snapshot: any = nil
	local ok = port.update(Ban.key(uid), function(old: any): any
		issue = nil
		snapshot = nil
		if
			old ~= nil
			and (type(old) ~= "table" or old.u ~= uid or type(old.history) ~= "table" or type(old.untilAt) ~= "number")
		then
			issue = "invalid ban record"
			return nil
		end
		if old then
			for i, event in old.history do
				if event.request == request then
					if i ~= #old.history or event.by ~= actor or event.what ~= (if lift then "unban" else "ban") then
						issue = "superseded"
						return nil
					end
					snapshot = { after = { active = old.active, untilAt = old.untilAt }, replayed = true }
					return nil
				end
			end
		end
		if lift then
			if not Ban.banned(old, now) then
				issue = "not banned"
				return nil
			end
		elseif
			Ban.banned(old, now)
			and (refuseOverlap or old.untilAt == 0 or (seconds > 0 and old.untilAt >= now + seconds))
		then
			issue = "existing ban"
			return nil
		end
		local rec, why
		if lift then
			rec, why = Ban.unban(old, uid, actor, reason, now)
		else
			rec, why = Ban.ban(old, uid, actor, reason, seconds, now)
		end
		if not rec then
			issue = why
			return nil
		end
		rec.history[#rec.history].request = request
		snapshot = {
			before = if old then { active = old.active, untilAt = old.untilAt } else nil,
			after = { active = rec.active, untilAt = rec.untilAt },
		}
		return rec
	end, uid)
	if not ok or not snapshot then
		return nil, issue or "ban write failed"
	end
	return snapshot, nil
end
return S
