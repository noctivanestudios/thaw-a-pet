--!strict
-- Non-authoritative, post-commit projection. Never make settlement depend on this store.
type Report = (number, number?, string, string, ((string) -> ())?) -> ()
local reportConflict: Report? = nil
local Players = game:GetService("Players")
local Data = script.Parent.Parent.Data
local PlayerData = require(Data.PlayerData)
local TradeStore = require(Data.TradeStore)
local PetReg = require(Data.PetReg)
local StorePort = require(Data.StorePort)
local AdminAudit = require(Data.AdminAudit)
local Registry = {}
function Registry.onConflict(fn: Report)
	reportConflict = fn
end
local enqueue: PetReg.Queue? = nil

local function schedule(delay: number, fn: () -> ())
	if delay == 0 then
		task.defer(fn)
	else
		task.delay(delay, fn)
	end
end

local function readTrade(id: string): any
	local ok, record = pcall(TradeStore.read, id)
	return if ok and type(record) == "table" and record.id == id then record else nil
end

local function conflict(job: PetReg.Job, previous: PetReg.Row?, status: string)
	if status ~= "dupe" or not previous then
		warn("[PetRegistry] unresolved write", job.key, status, job.row.tr)
		return
	end
	if job.row.st ~= "trade" then
		warn("[PetRegistry] admin conflict", job.uid)
		return
	end
	local report = reportConflict
	if not report then
		warn("[PetRegistry] missing handler")
		return
	end
	local prior = previous
	local function auditFor(receiver: number)
		return function(caseId: string)
			-- The reference pair, without player ids, identifies both copies even if
			-- the second holder is offline or the signal is still queued at load.
			local port = if PlayerData.USE_MOCK
				then StorePort.memory(PlayerData.NAMES.admin)
				else StorePort.dataStore(PlayerData.NAMES.admin)
			AdminAudit.append(port, {
				phase = "applied",
				at = os.time(),
				target = receiver,
				by = 0,
				byName = "System",
				ch = PlayerData.CHANNEL,
				job = string.sub(game.JobId, 1, 40),
				id = "dupe-" .. job.row.tr .. "-" .. job.uid,
				act = { k = "pet.dupe", uid = job.uid, caseId = caseId, first = prior.tr, second = job.row.tr },
				reason = "Conflicting ownership hops",
			})
		end
	end
	local checkAncestry = prior.st == "trade" and prior.h > job.row.h
	local reported: number? = nil
	local function resolve(attempt: number)
		local function retry(id: string)
			local delay = PetReg.RETRIES[attempt]
			if delay then
				schedule(delay, function()
					resolve(attempt + 1)
				end)
			else
				warn("[PetRegistry] unresolved ledger", id, job.uid)
			end
		end
		if checkAncestry then
			local chain = PetReg.chain(job.uid, prior.tr, readTrade, math.min(prior.h - job.row.h + 1, 16))
			for _, hop in chain.hops do
				if hop.id == job.row.tr then
					return
				end
			end
			if chain.issue == "unavailable" then
				retry(prior.tr)
				return
			elseif chain.issue or chain.nextId then
				warn("[PetRegistry] unresolved ancestry", job.uid)
				return
			end
			checkAncestry = false
		end
		local receiver: number
		local known = reported
		if known then
			receiver = known
		else
			local _, _, to = PetReg.transfer(readTrade(job.row.tr), job.uid)
			if not to then
				retry(job.row.tr)
				return
			end
			receiver = to
		end
		local other: number? = nil
		if prior.st == "trade" then
			local _, _, to = PetReg.transfer(readTrade(prior.tr), job.uid)
			other = to
		end
		-- Protect the known recipient immediately. The incident cache links a
		-- late second holder to the same case without another hard signal.
		if not reported then
			report(receiver, other, job.uid, job.row.tr, auditFor(receiver))
			reported = receiver
		elseif other then
			report(receiver, other, job.uid, job.row.tr, nil)
		end
		if prior.st == "trade" and not other then
			retry(prior.tr)
		end
	end
	resolve(1)
end

function Registry.duplicate(giver: number, receiver: number, uid: string, id: string)
	local report = reportConflict
	if report then
		task.defer(report, giver, receiver, uid, id, nil)
	end
end

function Registry.note(pet: any, id: string, at: number, kind: string, giver: number?, receiver: number?)
	local job = PetReg.job(pet, id, at, kind, giver)
	if not job then
		return
	end
	if receiver and job.row.h == 1 and not string.match(job.uid, "^legacy%-%d+$") then
		for _, player in Players:GetPlayers() do
			if player.UserId ~= giver and player.UserId ~= receiver then
				local profile = PlayerData.get(player)
				if profile and profile.pets[job.uid] and profile.pendingTrade == "" then
					Registry.duplicate(receiver, player.UserId, job.uid, id)
				end
			end
		end
	end
	if not enqueue then
		local name = PlayerData.NAMES.petReg
		local port = if PlayerData.USE_MOCK then StorePort.memory(name) else StorePort.dataStore(name)
		enqueue = PetReg.queue(port, conflict, schedule, TradeStore.read)
	end
	local queue = enqueue :: PetReg.Queue
	queue(job)
end

return Registry
