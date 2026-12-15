--!strict
-- SAFE-07. No players in registry keys or values. The trade ledger alone resolves holders.
local Provenance = require(script.Parent.PetProvenance)
local StorePort = require(script.Parent.StorePort)
local PetReg = {}
export type Row = { h: number, tr: string, at: number, st: string }
export type Job = { uid: string, key: string, row: Row, previous: string?, giver: number? }
export type Queue = (Job) -> ()
-- The online scan and the asynchronous ledger can discover the same copy in
-- either order. Score once per recipient, trade and uid. A third holder still
-- needs a freeze under the original case. Keep only recent conflicts in RAM.
type Incident = { audit: ((string) -> ())?, caseId: string?, holders: { [number]: boolean } }
function PetReg.incidents(cap: number)
	local recent: { [string]: Incident } = {}
	local ring: { string } = {}
	local slot = 1
	return function(trade: string, uid: string, receiver: number, other: number?): (Incident, boolean, boolean)
		local key = `{#trade}:{trade}:{#uid}:{uid}:{receiver}`
		local found = recent[key]
		local fresh = found == nil
		if not found then
			if ring[slot] then
				recent[ring[slot]] = nil
			end
			ring[slot] = key
			slot = slot % cap + 1
			found = { caseId = nil, holders = { [receiver] = true } } :: Incident
			recent[key] = found
		end
		local newHolder = other ~= nil and not found.holders[other]
		if other then
			found.holders[other] = true
		end
		return found, fresh, newHolder
	end
end
function PetReg.job(pet: any, trade: string, at: number, kind: string, giver: number?): Job?
	local pv = Provenance.get(pet)
	-- Pre-uid saves used "legacy-1" in every profile. Scope that synthetic id to
	-- its first recorded ledger card, retained by all subsequent receivers.
	local id = if string.match(pet.id, "^legacy%-%d+$") then pv.k else pet.id
	if type(id) ~= "string" or #id == 0 or #id > 48 then
		return nil
	end
	local h = pv.h or 0
	return {
		uid = pet.id,
		key = "R_" .. id,
		giver = giver,
		previous = if kind == "trade"
				and type(pv.tr) == "table"
				and #pv.tr > 1
			then Provenance.expand(pv.tr[#pv.tr - 1])
			else nil,
		row = { h = if kind == "remove" then h + 1 else h, tr = trade, at = at, st = kind },
	}
end

function PetReg.transform(old: any, nextRow: Row): (Row?, string)
	if old == nil then
		return nextRow, "first"
	end
	if type(old) ~= "table" or type(old.h) ~= "number" or type(old.tr) ~= "string" then
		return nil, "corrupt"
	end
	if old.tr == nextRow.tr then
		return nil, "repeat"
	end
	if old.st ~= "remove" and nextRow.h == old.h + 1 then
		return nextRow, "next"
	end
	if nextRow.h > old.h + 1 then
		return nil, "gap"
	end
	return nil, "dupe"
end

PetReg.RETRIES = table.freeze({ 1, 3, 9, 30, 60 })

-- A separate FIFO per pet. No races between an interrupted write and the
-- next local hop. No network calls on the trade's coroutine.
function PetReg.queue(
	port: StorePort.Port,
	conflict: (Job, Row?, string) -> (),
	schedule: (number, () -> ()) -> (),
	read: ((string) -> any)?
): Queue
	local queues: { [string]: { Job } } = {}
	local delays = PetReg.RETRIES
	local function process(key: string, attempt: number)
		local list = queues[key]
		local job = list[1]
		local result: string = "retry"
		local previous: Row? = nil
		-- Read the previous holder outside UpdateAsync. A cloned record can have
		-- a numerically perfect hop count despite coming from the wrong account.
		local prior = job.previous
		local holder: number? = nil
		if read and prior and job.giver then
			local ok, ledger = pcall(read, prior)
			if ok and type(ledger) == "table" and ledger.id == prior then
				local _, _, receiver = PetReg.transfer(ledger, job.uid)
				holder = receiver
			end
		end
		local sent, ok = pcall(port.update, key, function(old: any): any
			local value, status = PetReg.transform(old, job.row)
			previous = old
			if value and prior and read and job.giver then
				if not holder then
					result = "retry"
					return nil
				end
				if holder ~= job.giver or (old and old.tr ~= prior) then
					previous = old or { h = job.row.h - 1, tr = prior, st = "trade", at = 0 }
					result = "dupe"
					return nil
				end
			end
			result = status
			return value
		end)
		if not sent or not ok then
			result = "retry"
		end
		if (result == "gap" or result == "retry") and attempt <= #delays then
			schedule(delays[attempt], function()
				process(key, attempt + 1)
			end)
			return
		end
		table.remove(list, 1)
		if #list == 0 then
			queues[key] = nil
		else
			schedule(0, function()
				process(key, 1)
			end)
		end
		if result ~= "first" and result ~= "next" and result ~= "repeat" then
			conflict(job, previous, result)
		end
	end
	return function(job: Job)
		local key = job.key
		if queues[key] then
			table.insert(queues[key], job)
			return
		end
		queues[key] = { job }
		schedule(0, function()
			process(key, 1)
		end)
	end
end

function PetReg.transfer(ledger: any, uid: string): (any?, number?, number?)
	if type(ledger) ~= "table" or ledger.state ~= "committed" or not ledger.a or not ledger.b then
		return nil, nil, nil
	end
	for _, side in { ledger.a, ledger.b } do
		for _, card in side.give or {} do
			if card.id == uid then
				return card, side.u, if side == ledger.a then ledger.b.u else ledger.a.u
			end
		end
	end
	return nil, nil, nil
end

-- Walk backwards using the PRE-transfer origin on every ledger card.
-- Bound each read request. An admin can continue from the returned ledger id.
function PetReg.chain(uid: string, latest: string, read: (string) -> any, cap: number): any
	local out: any = { hops = {} }
	local seen: { [string]: boolean } = {}
	local cursor: string? = latest
	while cursor and #out.hops < cap do
		local id = cursor :: string
		if seen[id] then
			out.issue = "cycle"
			break
		end
		seen[id] = true
		local ledger = read(id)
		local card, from, to = PetReg.transfer(ledger, uid)
		if not card or ledger.id ~= id then
			out.issue = "unavailable"
			break
		end
		table.insert(out.hops, { id = id, at = ledger.at, from = from, to = to })
		local pv = Provenance.get(card)
		out.origin = pv
		cursor = if type(pv.tr) == "table" and #pv.tr > 0 then Provenance.expand(pv.tr[#pv.tr]) else nil
	end
	out.nextId = cursor
	return out
end

return PetReg
