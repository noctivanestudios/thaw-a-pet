--!strict
-- Bans (spec rev 164, ADM-05): one record per user in the channel's bans store (`ThawPet_<channel>_Bans_v1`,
-- key `B_<userId>`, an RTBF key template). Pure: the record shape, ban, unban and whether a ban holds now.
-- The admin place writes the record and pings the game servers; Systems/Bans checks it at join, on the ping
-- and on a slow sweep, and kicks with a plain message (the reason stays for the admins).

local BanLogic = {}

BanLogic.VERSION = 1
BanLogic.MAX_SECONDS = 365 * 86400 -- the longest timed ban; 0 = until unbanned
BanLogic.HISTORY_MAX = 20
BanLogic.KICK_MESSAGE = "You can't join Thaw a Pet! right now."

export type Entry = { request: string?, at: number, by: number, what: string, reason: string, untilAt: number }
export type Record = {
	v: number,
	u: number,
	active: boolean,
	untilAt: number, -- os.time the ban ends; 0 = until unbanned
	reason: string,
	by: number,
	at: number,
	history: { Entry },
}

function BanLogic.key(userId: number): string
	return `B_{userId}`
end

local function finite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

-- Whether a stored record bans its user at `now`.
function BanLogic.banned(rec: any, now: number): boolean
	if type(rec) ~= "table" or rec.active ~= true then
		return false
	end
	local untilAt = if finite(rec.untilAt) then rec.untilAt else 0
	return untilAt == 0 or now < untilAt
end

local function history(old: any): { Entry }
	local out: { Entry } = {}
	if type(old) == "table" and type(old.history) == "table" then
		for _, e in old.history do
			if type(e) == "table" then
				table.insert(out, e :: any)
			end
		end
	end
	return out
end

local function push(list: { Entry }, e: Entry)
	table.insert(list, e)
	while #list > BanLogic.HISTORY_MAX do
		table.remove(list, 1)
	end
end

-- The record after a ban for `seconds` (0: until unbanned). nil and why when the arguments are not usable.
function BanLogic.ban(
	old: any,
	userId: number,
	by: number,
	reason: string,
	seconds: number,
	now: number
): (Record?, string?)
	if not finite(seconds) or seconds < 0 or seconds > BanLogic.MAX_SECONDS or math.floor(seconds) ~= seconds then
		return nil, "duration must be 0 (until unbanned) or up to 365 days in seconds"
	end
	if type(reason) ~= "string" or #reason < 5 or #reason > 200 then
		return nil, "reason must be 5-200 characters"
	end
	local untilAt = if seconds == 0 then 0 else now + seconds
	local h = history(old)
	push(h, { at = now, by = by, what = "ban", reason = reason, untilAt = untilAt })
	return {
		v = BanLogic.VERSION,
		u = userId,
		active = true,
		untilAt = untilAt,
		reason = reason,
		by = by,
		at = now,
		history = h,
	},
		nil
end

-- The record after an unban (the history keeps the ban).
function BanLogic.unban(old: any, userId: number, by: number, reason: string, now: number): (Record?, string?)
	if type(reason) ~= "string" or #reason < 5 or #reason > 200 then
		return nil, "reason must be 5-200 characters"
	end
	local h = history(old)
	push(h, { at = now, by = by, what = "unban", reason = reason, untilAt = 0 })
	return {
		v = BanLogic.VERSION,
		u = userId,
		active = false,
		untilAt = 0,
		reason = reason,
		by = by,
		at = now,
		history = h,
	},
		nil
end

return BanLogic
