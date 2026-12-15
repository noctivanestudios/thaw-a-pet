--!strict
-- The admin console's access gate (spec rev 164, ADM-01, ADM-04). Pure, so tests/AdminGate.spec drives it;
-- the admin place's server calls it on every request. The allowlist itself lives only in the admin place's
-- server code (ServerScriptService, never replicated); nothing in the game place has an admin remote.
--
-- * Who: a UserId on the allowlist has a role: `write` (may change data), `live` (may use the prod channel).
--   Anyone else is kicked at join and refused on every request.
-- * What: requests are reads (no confirm) or writes. A write is two calls: `preview` (validated, shows what
--   would change, returns a single-use token bound to the admin, the channel and the action, valid
--   TOKEN_TTL s) and `commit` (the token, a typed reason of 5-200 characters, and on the prod channel the
--   typed word LIVE). The server re-validates at commit.
-- * How often: token buckets per admin and class (reads, previews, commits).

local AdminGate = {}

AdminGate.TOKEN_TTL = 120
AdminGate.REASON_MIN = 5
AdminGate.REASON_MAX = 200
AdminGate.LIVE_WORD = "LIVE"
AdminGate.LIVE_CHANNEL = "prod"
AdminGate.CHANNELS = { dev = true, prod = true } :: { [string]: boolean }

-- Request names by class.
AdminGate.READS = {
	hello = true,
	setChannel = true,
	findUser = true,
	profile = true,
	journal = true,
	cases = true,
	trades = true,
	ledger = true,
	versions = true,
	servers = true,
	liveops = true,
	kill = true, -- spec rev 166 (SAFE-05): the kill switch record, the config and the server states
	audit = true,
	preview = true, -- validated as a preview of a write (below)
	commit = true,
} :: { [string]: boolean }

AdminGate.WRITES = {
	act = true, -- one admin action on a profile (ProfileStore message)
	ban = true,
	unban = true,
	kick = true,
	staff = true,
	confirmCase = true,
	recovery = true,
	revert = true, -- a committed trade back (both players offline, locked)
	rollback = true, -- a profile back to a stored version (player offline, locked)
	opAdd = true, -- a live-ops op (boost, event, announcement)
	opCancel = true,
	kill = true, -- spec rev 166 (SAFE-05): pause or resume one kill switch (all servers or one JobId, optional end)
} :: { [string]: boolean }

-- (rate per second, burst) per class
AdminGate.RATES = {
	read = { 4, 10 },
	preview = { 1, 4 },
	commit = { 0.34, 2 },
} :: { [string]: { number } }

export type Role = { name: string, write: boolean, live: boolean }
export type Allowlist = { [number]: Role }

local function whole(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge and math.floor(n) == n
end

-- The role of a user, or nil (not an admin).
function AdminGate.role(allow: Allowlist, userId: any): Role?
	if not whole(userId) or userId <= 0 then
		return nil
	end
	local r = allow[userId]
	if type(r) ~= "table" then
		return nil
	end
	return r
end

-- The class a request counts against.
function AdminGate.class(name: string): string
	if name == "preview" then
		return "preview"
	elseif name == "commit" then
		return "commit"
	end
	return "read"
end

-- Whether `role` may run request `name` (a write kind for preview/commit) on `channel`.
function AdminGate.permits(role: Role?, name: string, kind: string?, channel: string): (boolean, string?)
	if role == nil then
		return false, "not an admin"
	end
	if not AdminGate.CHANNELS[channel] then
		return false, "channel"
	end
	if name == "setChannel" then
		return true, nil
	end
	if AdminGate.READS[name] and name ~= "preview" and name ~= "commit" then
		return true, nil
	end
	if name == "preview" or name == "commit" then
		if name == "preview" and (type(kind) ~= "string" or not AdminGate.WRITES[kind]) then
			return false, "unknown write"
		end
		if not role.write then
			return false, "read-only admin"
		end
		if channel == AdminGate.LIVE_CHANNEL and not role.live then
			return false, "no LIVE access"
		end
		return true, nil
	end
	return false, "unknown request"
end

-- Switching to the prod channel needs the LIVE role and the typed word.
function AdminGate.channelSwitch(role: Role?, channel: any, typed: any): (boolean, string?)
	if role == nil then
		return false, "not an admin"
	end
	if type(channel) ~= "string" or not AdminGate.CHANNELS[channel] then
		return false, "channel"
	end
	if channel == AdminGate.LIVE_CHANNEL then
		if not role.live then
			return false, "no LIVE access"
		end
		if typed ~= AdminGate.LIVE_WORD then
			return false, "type LIVE to switch to live data"
		end
	end
	return true, nil
end

function AdminGate.reasonOk(reason: any): boolean
	return type(reason) == "string" and #reason >= AdminGate.REASON_MIN and #reason <= AdminGate.REASON_MAX
end

-- Commit-time checks: the typed reason, and LIVE on the prod channel.
function AdminGate.commitOk(channel: string, reason: any, typed: any): (boolean, string?)
	if not AdminGate.reasonOk(reason) then
		return false, "type a reason (5-200 characters)"
	end
	if channel == AdminGate.LIVE_CHANNEL and typed ~= AdminGate.LIVE_WORD then
		return false, "type LIVE to change live data"
	end
	return true, nil
end

-- Tokens -------------------------------------------------------------------------------------------------

export type Pending = { admin: number, channel: string, kind: string, payload: any, expires: number }
export type Tokens = { [string]: Pending }

function AdminGate.issue(
	tokens: Tokens,
	token: string,
	admin: number,
	channel: string,
	kind: string,
	payload: any,
	now: number
)
	-- an admin holds one pending write at a time: a new preview replaces the last
	for t, p in tokens do
		if p.admin == admin or p.expires <= now then
			tokens[t] = nil
		end
	end
	tokens[token] =
		{ admin = admin, channel = channel, kind = kind, payload = payload, expires = now + AdminGate.TOKEN_TTL }
end

-- The pending write of `token` (single use: it is removed), or nil and why. Another admin's attempt leaves the
-- token to its owner (SAFE-05 review S5-M2: a foreign token neither writes nor burns the owner's preview).
function AdminGate.consume(tokens: Tokens, token: any, admin: number, channel: string, now: number): (Pending?, string?)
	if type(token) ~= "string" then
		return nil, "token"
	end
	local p = tokens[token]
	if p == nil then
		return nil, "no such preview (expired or used)"
	end
	if p.admin ~= admin then
		return nil, "not your preview"
	end
	tokens[token] = nil
	if p.expires <= now then
		return nil, "the preview expired: preview again"
	end
	if p.channel ~= channel then
		return nil, "the channel changed since the preview"
	end
	return p, nil
end

-- Rate limits ----------------------------------------------------------------------------------------------

export type Bucket = { tokens: number, last: number }
export type Buckets = { [string]: Bucket }

function AdminGate.allow(buckets: Buckets, admin: number, class: string, now: number): boolean
	local rate = AdminGate.RATES[class] or AdminGate.RATES.read
	local key = `{admin}:{class}`
	local b = buckets[key]
	if not b then
		b = { tokens = rate[2], last = now }
		buckets[key] = b
	end
	b.tokens = math.min(rate[2], b.tokens + math.max(0, now - b.last) * rate[1])
	b.last = now
	if b.tokens >= 1 then
		b.tokens -= 1
		return true
	end
	return false
end

-- Arguments -------------------------------------------------------------------------------------------------

function AdminGate.userId(x: any): number?
	if whole(x) and x > 0 and x < 2 ^ 53 then
		return x
	end
	return nil
end

function AdminGate.text(x: any, min: number, max: number): string?
	if type(x) == "string" and #x >= min and #x <= max then
		return x
	end
	return nil
end

function AdminGate.int(x: any, min: number, max: number): number?
	if whole(x) and x >= min and x <= max then
		return x
	end
	return nil
end

return AdminGate
