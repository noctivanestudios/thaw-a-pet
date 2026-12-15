--!strict
-- Writes a kill switch change (GAME_SPEC §4 Security "Containment: kill switches", spec rev 166; SAFE-05).
-- Shared by the admin place's Writer (`kill` kind; later RBAC-02's staff commands) and the game's Studio QA
-- command. Order (docs/notes/ANTICHEAT-RBAC-166.md 5.1 "Live in seconds"): the DataStore record first (the
-- source of truth; Logic/KillLogic.apply validates and bumps its rev), then the MemoryStore mirror (servers
-- read it every 10 s), then a MessagingService ping (servers re-read within about 1-3 s; best effort). A
-- failed mirror or ping only slows the change down: the servers' polls still find the record.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local KillSwitches = require(ReplicatedStorage.Shared.Config.KillSwitches)
local KillLogic = require(ReplicatedStorage.Shared.Logic.KillLogic)
local StorePort = require(script.Parent.StorePort)

local KillStore = {}

-- Sets the mirror to `record` unless it already holds that rev or a newer one. (ok, err?)
export type Mirror = (record: KillLogic.Record) -> (boolean, string?)
-- Reads the mirror: (ok, value) where value is nil when the key is missing or expired.
export type MirrorRead = () -> (boolean, any)
-- Publishes a ping to the channel's servers. (ok, err?)
export type Publish = (data: { [string]: any }) -> (boolean, string?)

export type Result = {
	record: KillLogic.Record?,
	before: KillLogic.Entry?,
	why: string?, -- the write was refused or failed: nothing else ran
	mirrored: boolean,
	pinged: boolean,
	note: string?, -- what failed after the record was written
}

-- Writes `change` (Logic/KillLogic.Change, reason and by included) at `now`.
function KillStore.write(port: StorePort.Port, mirror: Mirror, publish: Publish, change: any, now: number): Result
	local why: string? = nil
	local before: KillLogic.Entry? = nil
	local written: KillLogic.Record? = nil
	local wrote = port.update(KillSwitches.KEY, function(old: any): any
		local current = KillLogic.parse(old)
		before = if current
				and type(change) == "table"
				and type(change.id) == "string"
			then current.sw[change.id]
			else nil
		local nextRecord, reason = KillLogic.apply(old, change, now)
		why = reason
		written = nextRecord
		return nextRecord
	end)
	if why then
		return { why = why, mirrored = false, pinged = false }
	end
	local record = written
	if not wrote or record == nil then
		return { why = "kill switch write failed", mirrored = false, pinged = false }
	end
	local notes = {}
	local mirrored, mirrorErr = mirror(record)
	if not mirrored then
		table.insert(notes, `mirror failed ({mirrorErr or "?"}): servers read the record within about a minute`)
	end
	local pinged, pingErr = publish({ t = KillSwitches.PING, rev = record.rev })
	if not pinged then
		table.insert(
			notes,
			`ping failed ({pingErr or "?"}): servers read the {if mirrored then "mirror within 10 s" else "record"}`
		)
	end
	return {
		record = record,
		before = before,
		mirrored = mirrored,
		pinged = pinged,
		note = if #notes > 0 then table.concat(notes, "; ") else nil,
	}
end

-- Whether the mirror should keep `old` instead of `record`: a readable mirror at this rev or a newer one. An
-- unreadable mirror value is replaced (the record is the source of truth).
local function keeps(old: any, record: KillLogic.Record): boolean
	local current = KillLogic.parse(old)
	return current ~= nil and old ~= nil and current.rev >= record.rev
end

-- The mirror over a MemoryStore hash map (UpdateAsync: a newer rev already stored is kept, so two writers
-- racing, or finishing in reverse order, never move the mirror back). Every write renews the expiry (the
-- MemoryStore maximum).
function KillStore.mirrorTo(map: MemoryStoreHashMap): (Mirror, MirrorRead)
	local function set(record: KillLogic.Record): (boolean, string?)
		local ok, err = pcall(function()
			map:UpdateAsync(KillSwitches.KEY, function(old: any): any
				if keeps(old, record) then
					return nil -- a newer (or this) rev is there: keep it
				end
				return record
			end, KillSwitches.MIRROR_EXPIRY)
		end)
		return ok, if ok then nil else tostring(err)
	end
	local function get(): (boolean, any)
		local value = nil
		local ok, err = pcall(function()
			value = map:GetAsync(KillSwitches.KEY)
		end)
		if not ok then
			return false, err
		end
		return true, value
	end
	return set, get
end

-- An in-memory mirror (tests, Studio on mock data): the same newer-rev rule; `failNext(n)` makes the next n
-- reads and writes fail.
function KillStore.memoryMirror(): (Mirror, MirrorRead, (n: number) -> ())
	local stored: any = nil
	local fails = 0
	local function failing(): boolean
		if fails > 0 then
			fails -= 1
			return true
		end
		return false
	end
	local function set(record: KillLogic.Record): (boolean, string?)
		if failing() then
			return false, "memory mirror: failing (test)"
		end
		if not keeps(stored, record) then
			stored = StorePort.deepCopy(record)
		end
		return true, nil
	end
	local function get(): (boolean, any)
		if failing() then
			return false, "memory mirror: failing (test)"
		end
		return true, StorePort.deepCopy(stored)
	end
	return set, get, function(n: number)
		fails = math.max(0, math.floor(n))
	end
end

return KillStore
