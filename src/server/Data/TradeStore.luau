--!strict
-- The trade ledger (GAME_SPEC §4 Trade, TRD-02): DataStore `ThawPet_<channel>_Trades_v1`, one key
-- `trade_<id>` per trade, written once. `decide(id, proposed)` is the only write: a conditional
-- UpdateAsync that stores `proposed` only when the key is empty and otherwise keeps what is there, then
-- reports the final state. The transform never yields and may run several times (Roblox re-runs it on
-- a conflicting write); the last run's view is the answer. A failed call does not prove the write did
-- not happen (Roblox data store docs), so the caller asks again with the same id: the answer converges.
-- Studio on ProfileStore.Mock keeps the ledger in memory too (data never mixes stores).

local DataStoreService = game:GetService("DataStoreService")
local RunService = game:GetService("RunService")

local PlayerData = require(script.Parent.PlayerData)
local TradeJournal = require(script.Parent.TradeJournal)

local TradeStore = {}

TradeStore.RETRY_DELAYS = { 1, 2, 4 } -- s between attempts of one decide

local memory: { [string]: any } = {}
local live: DataStore? = nil
local qaFailures = 0 -- Studio QA: the next n attempts throw
local writes = 0

local function deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for k, v in value do
		copy[k] = deepCopy(v)
	end
	return copy
end

local function liveStore(): DataStore
	if not live then
		live = DataStoreService:GetDataStore(PlayerData.NAMES.trades)
	end
	return live :: DataStore
end

-- One attempt: (true, state?, value?) or (false, error).
local function attempt(key: string, proposed: any): (boolean, any, any)
	local seen: any = nil
	local wrote = false
	local ok, err = pcall(function(): boolean
		if qaFailures > 0 then
			qaFailures -= 1
			error("QA: ledger failure")
		end
		if PlayerData.USE_MOCK then
			seen = memory[key]
			if seen == nil then
				memory[key] = deepCopy(proposed)
				wrote = true
			end
			return true
		end
		liveStore():UpdateAsync(key, function(old: any): any
			seen = old
			if old == nil then
				wrote = true
				return proposed
			end
			wrote = false
			return nil -- keep the stored decision
		end)
		return true
	end)
	if not ok then
		return false, err, nil
	end
	if wrote then
		writes += 1
	end
	local value = if wrote then proposed else seen
	if not TradeJournal.isLedger(value) then
		warn(`[TradeStore] unreadable ledger entry {key}`)
		return true, nil, nil
	end
	return true, value.state, value
end

-- The ledger's final state for trade `id` ("committed" | "aborted") and its value, storing `proposed`
-- if the key is empty. nil when every attempt failed (the outcome is unknown).
function TradeStore.decide(id: string, proposed: any): (string?, any?)
	local key = TradeJournal.key(id)
	for i = 1, #TradeStore.RETRY_DELAYS + 1 do
		if i > 1 then
			task.wait(TradeStore.RETRY_DELAYS[i - 1])
		end
		local ok, state, value = attempt(key, proposed)
		if ok then
			return state, value
		end
		warn(`[TradeStore] decide {key} failed (attempt {i}): {state}`)
	end
	return nil, nil
end

-- Reads a ledger entry for support and QA (no write). nil when missing or the read failed.
function TradeStore.read(id: string): any?
	local key = TradeJournal.key(id)
	if PlayerData.USE_MOCK then
		return deepCopy(memory[key])
	end
	local ok, value = pcall(function()
		return liveStore():GetAsync(key)
	end)
	return if ok then value else nil
end

-- Studio QA: the next `n` ledger attempts throw (a store outage; retries included).
function TradeStore.failNextForQA(n: number)
	assert(RunService:IsStudio(), "QA only")
	qaFailures = math.max(0, math.floor(n))
end

-- Ledger writes this server made (engine tests: one write per trade).
function TradeStore.writes(): number
	return writes
end

return TradeStore
