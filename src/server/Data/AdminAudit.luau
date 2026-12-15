--!strict
-- The admin-action audit log (spec rev 164, ADM-06): who, when, target, action, before/after, reason. Every
-- admin request that changes anything appends here, and so does the game server that applies it. Store
-- `ThawPet_<channel>_Admin_v1`: key `A_<targetUserId>` (per player, newest last, an RTBF key template) and key
-- `feed` (every entry of the channel, newest last, for the console's audit screen). Live-ops ops have no
-- target and go to `feed` only. Entries are deduplicated by (id, phase), so a retried append is stored once.

local StorePort = require(script.Parent.StorePort)

local AdminAudit = {}

AdminAudit.VERSION = 1
AdminAudit.PER_PLAYER = 500
AdminAudit.FEED = 400
AdminAudit.FEED_KEY = "feed"

export type Entry = {
	id: string, -- the request / op id (shared by its phases)
	phase: string, -- "request" | "applied" | "refused" | "done" | "failed" | "queued"
	at: number,
	by: number, -- admin UserId (0: a game server applying a queued action)
	byName: string?,
	target: number?, -- player UserId, nil for live-ops
	act: { [string]: any }, -- the action (kind and arguments)
	reason: string?,
	before: { [string]: any }?,
	after: { [string]: any }?,
	ch: string, -- channel
	note: string?,
	via: string?,
	placeVersion: number?,
	job: string?, -- the server that applied it
}

function AdminAudit.key(userId: number): string
	return `A_{userId}`
end

-- The private Recovery plan keeps complete records for stale-data checks.
-- Neither a preview nor an audit needs a pet's nickname or transfer history.
function AdminAudit.balances(rows: any): any
	if type(rows) ~= "table" then
		return rows
	end
	local output = rows
	for uid, row in rows do
		if type(row) == "table" and type(row.record) == "table" then
			if output == rows then
				output = table.clone(rows)
			end
			local r = row.record
			local projected = table.clone(row)
			projected.record = { id = r.id, sp = r.sp, sz = r.sz, sk = r.sk, stars = r.stars, va = r.va }
			output[uid] = projected
		end
	end
	return output
end

local function publicEntry(entry: any): any
	if type(entry) ~= "table" then
		return entry
	end
	local before, after = AdminAudit.balances(entry.before), AdminAudit.balances(entry.after)
	if before == entry.before and after == entry.after then
		return entry
	end
	local copy = table.clone(entry)
	copy.before, copy.after = before, after
	return copy
end

local function appendTo(old: any, entry: Entry, cap: number): { [string]: any }
	local list: { any } = {}
	if type(old) == "table" and type(old.e) == "table" then
		for _, e in old.e do
			if type(e) == "table" then
				if e.id == entry.id and e.phase == entry.phase then
					return old -- stored already (a retried append)
				end
				table.insert(list, e)
			end
		end
	end
	table.insert(list, publicEntry(entry))
	while #list > cap do
		table.remove(list, 1)
	end
	return { v = AdminAudit.VERSION, e = list }
end
AdminAudit.appendTo = appendTo

-- Appends `entry` to its player's log (when it has a target) and to the feed. True when both writes landed.
function AdminAudit.append(port: StorePort.Port, entry: Entry): boolean
	entry.via = entry.via or "game"
	entry.placeVersion = entry.placeVersion or game.PlaceVersion
	entry.job = entry.job or game.JobId
	local ok = true
	if type(entry.target) == "number" then
		ok = port.update(AdminAudit.key(entry.target), function(old: any): any
			return appendTo(old, entry, AdminAudit.PER_PLAYER)
		end, entry.target)
	end
	local fed = port.update(AdminAudit.FEED_KEY, function(old: any): any
		return appendTo(old, entry, AdminAudit.FEED)
	end)
	return ok and fed
end

-- A log's entries, newest first (`userId` nil: the feed).
function AdminAudit.read(port: StorePort.Port, userId: number?): (boolean, { any })
	local ok, value = port.get(if userId then AdminAudit.key(userId) else AdminAudit.FEED_KEY)
	if not ok then
		return false, {}
	end
	local out = {}
	if type(value) == "table" and type(value.e) == "table" then
		for i = #value.e, 1, -1 do
			table.insert(out, publicEntry(value.e[i]))
		end
	end
	return true, out
end

return AdminAudit
