--!strict
local Config = require(script.Parent.StaffConfig)
local StorePort = require(script.Parent.StorePort)
local Rbac = {}
local rank: { [string]: number } = { Helper = 1, Moderator = 2, Admin = 3, Owner = 4 }
local caps: { [string]: number } = { Helper = 30, Moderator = 20, Admin = 60 }
-- 0 forbids the command on this surface, including for owners.
local commands: { [string]: { number } } = {
	summary = { 1, 1 },
	spectate = { 1, 0 },
	companion = { 4, 0 }, -- private self-only display, game server only
	warn = { 1, 1 },
	events = { 2, 2 },
	kick = { 2, 2 },
	freeze = { 2, 2 },
	shortBan = { 2, 2 },
	longBan = { 3, 3 },
	permanent = { 0, 3 },
	unban = { 0, 3 },
	confirmCase = { 0, 2 },
	wave = { 0, 3 },
	killLocal = { 3, 3 },
	kill = { 3, 3 },
	announce = { 3, 3 },
	act = { 0, 3 },
	revert = { 0, 3 },
	rollback = { 0, 3 },
	recovery = { 0, 3 },
	liveops = { 0, 3 },
	staff = { 0, 3 },
	grantAdmin = { 0, 4 },
	tune = { 0, 4 },
	prod = { 0, 1 },
}
local readOnly: { [string]: boolean } = { summary = true, spectate = true, events = true, prod = true }
Rbac.CAP = 100
Rbac.TTL = 600
Rbac.KEY = "staff"
function Rbac.empty(): any
	return { v = 1, rev = 0, members = {}, log = {} }
end

local function positive(n: any): boolean
	return type(n) == "number" and n > 0 and n % 1 == 0 and n <= 9007199254740991
end
function Rbac.valid(rec: any): boolean
	if
		type(rec) ~= "table"
		or rec.v ~= 1
		or (not positive(rec.rev) and rec.rev ~= 0)
		or type(rec.members) ~= "table"
		or type(rec.log) ~= "table"
		or #rec.log > 50
	then
		return false
	end
	local count = 0
	for key, member in rec.members do
		count += 1
		local id = if type(key) == "string" then tonumber(key) else nil
		if
			count > Rbac.CAP
			or not positive(id)
			or tostring(id) ~= key
			or Config.OWNERS[id :: number]
			or type(member) ~= "table"
			or not rank[member.r]
			or member.r == "Owner"
		then
			return false
		end
	end
	return true
end

function Rbac.role(rec: any, userId: number): string?
	if Config.OWNERS[userId] then
		return "Owner"
	end
	local row = if rec then rec.members[tostring(userId)] else nil
	if row and row.r ~= "Owner" and rank[row.r] then
		return row.r
	end
	return nil
end

function Rbac.can(
	role: string?,
	surface: string,
	cmd: string,
	actor: number,
	target: number?,
	targetRole: string?
): (boolean, string?)
	local rule = commands[cmd]
	local required = if rule and surface == "game" then rule[1] elseif rule and surface == "place" then rule[2] else 0
	if not role or not rank[role] or required == 0 or rank[role] < required then
		return false, "permission"
	end
	if not readOnly[cmd] and target then
		if actor == target then
			return false, "self"
		end
		if targetRole and (rank[targetRole] or 4) >= rank[role] then
			return false, "target role"
		end
	end
	return true, nil
end

-- Pure transform, safe to re-run on UpdateAsync contention. Only the admin
-- place writer commits this record. Owners cannot be stored or removed here.
function Rbac.change(
	old: any,
	actor: number,
	target: number,
	desired: string,
	now: number,
	note: string,
	revision: number,
	request: string?
): (any?, string?)
	local rec = if old == nil then Rbac.empty() else old
	if not Rbac.valid(rec) or not positive(actor) or not positive(target) then
		return nil, "invalid roster or user"
	end
	if request then
		for _, e in rec.log do
			if type(e) == "table" and e.request == request then
				if e.by == actor and e.u == target and e.to == desired and e.revision == revision then
					return nil, "recorded"
				end
				return nil, "request mismatch"
			end
		end
	end
	if rec.rev ~= revision then
		return nil, "roster changed"
	end
	if desired ~= "revoke" and (not rank[desired] or desired == "Owner") then
		return nil, "invalid role"
	end
	local prior = Rbac.role(rec, target)
	local role = Rbac.role(rec, actor)
	local allowed, why =
		Rbac.can(role, "place", if desired == "Admin" then "grantAdmin" else "staff", actor, target, prior)
	if not allowed then
		return nil, why
	end
	if prior == desired or (not prior and desired == "revoke") then
		return nil, "unchanged"
	end
	local members: any = table.clone(rec.members)
	local log: any = table.clone(rec.log)
	members[tostring(target)] = if desired == "revoke" then nil else { r = desired, by = actor, at = now, note = note }
	table.insert(
		log,
		{ request = request, revision = revision, u = target, from = prior, to = desired, by = actor, at = now }
	)
	if #log > 50 then
		table.remove(log, 1)
	end
	local result = { v = 1, rev = rec.rev + 1, members = members, log = log }
	if not Rbac.valid(result) then
		return nil, "roster full"
	end
	return result, nil
end

function Rbac.quota(old: any, role: string, cmd: string, now: number, request: string): (any?, string?)
	local cap = caps[role]
	if not cap or readOnly[cmd] or (role == "Moderator" and cmd == "warn") then
		return nil, "exempt"
	end
	local list = {}
	if old ~= nil and type(old) ~= "table" then
		return nil, "invalid counter"
	end
	for _, row in old or {} do
		if type(row) ~= "table" or type(row.at) ~= "number" then
			return nil, "invalid counter"
		end
		if row.id == request then
			return nil, "recorded"
		end
		if row.at > now - 3600 then
			table.insert(list, row)
		end
	end
	if #list >= cap then
		return nil, "hourly cap"
	end
	table.insert(list, { id = request, at = now })
	return list, nil
end

function Rbac.charge(
	port: StorePort.Port,
	actor: number,
	role: string,
	cmd: string,
	now: number,
	request: string
): (boolean, string?)
	if role == "Owner" or readOnly[cmd] or (role == "Moderator" and cmd == "warn") then
		return true, nil
	end
	if not caps[role] then
		return false, "permission"
	end
	local issue: string? = nil
	local ok = port.update("quota_" .. tostring(actor), function(old: any): any
		local nextValue, why = Rbac.quota(old, role, cmd, now, request)
		issue = why
		return nextValue
	end, actor)
	if not ok then
		return false, "quota unavailable"
	end
	if issue and issue ~= "recorded" then
		return false, issue
	end
	return true, nil
end

function Rbac.cache(port: StorePort.Port, now: () -> number)
	local rec: any = nil
	local readAt = -math.huge
	local cache = {}
	function cache.refresh(): boolean
		local ok, value = port.get(Rbac.KEY)
		if not ok then
			return false
		end
		if value == nil then
			value = Rbac.empty()
		end
		if not Rbac.valid(value) or (rec and rec.rev > value.rev) then
			return false
		end
		rec = value
		readAt = now()
		return true
	end
	function cache.snapshot(): any
		return if now() - readAt >= Rbac.TTL then nil else rec
	end
	function cache.role(id: number): string?
		return Rbac.role(cache.snapshot(), id)
	end
	return cache
end
-- Register before the first read. A ping received while the read yields
-- schedules another read so an old response cannot hide a revocation.
function Rbac.bindRefresh(cache: any, subscribe: (() -> ()) -> (), unavailable: () -> ()): () -> ()
	local refreshing = false
	local again = false
	local function refresh()
		if refreshing then
			again = true
			return
		end
		refreshing = true
		repeat
			again = false
			local ok, refreshed = pcall(cache.refresh)
			if not ok or not refreshed then
				unavailable()
			end
		until not again
		refreshing = false
	end

	subscribe(refresh)
	return refresh
end
return Rbac
