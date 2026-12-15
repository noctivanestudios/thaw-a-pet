--!strict
-- A small key-value port over a standard data store (spec rev 164): the journal, trade index, admin audit
-- log, bans and live-ops record go through it, so tests and Studio's mock sessions swap in memory. Every
-- call is pcall-guarded and retried with backoff (AGENTS.md); a failed UpdateAsync does not prove the write
-- did not happen (docs "Data store error codes and limits"), so every transform given to `update` is
-- idempotent (batch ids, ids of entries). `update` associates the user's id with the key when one is given
-- (the transform's second return value, the GDPR/RTBF user-id association of UpdateAsync).

local DataStoreService = game:GetService("DataStoreService")

local StorePort = {}

StorePort.RETRY_DELAYS = { 1, 2 } -- s between attempts (3 attempts)

export type Port = {
	name: string,
	get: (key: string) -> (boolean, any),
	-- `fn` gets the stored value (nil when empty) and returns the new one, or nil to store nothing
	update: (key: string, fn: (old: any) -> any, userId: number?) -> boolean,
	remove: (key: string) -> boolean,
	-- memory ports only: the next n calls fail (tests)
	failNext: ((n: number) -> ())?,
	-- memory ports only: every stored key (tests)
	dump: (() -> { [string]: any })?,
}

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
StorePort.deepCopy = deepCopy

local function retried<T>(fn: () -> T): (boolean, T?)
	for i = 1, #StorePort.RETRY_DELAYS + 1 do
		if i > 1 then
			task.wait(StorePort.RETRY_DELAYS[i - 1])
		end
		local ok, value = pcall(fn)
		if ok then
			return true, value
		end
		warn(`[StorePort] attempt {i} failed: {value}`)
	end
	return false, nil
end

-- A port over the standard data store `name` (opened on first use).
function StorePort.dataStore(name: string): Port
	local store: DataStore? = nil
	local function ds(): DataStore
		if not store then
			store = DataStoreService:GetDataStore(name)
		end
		return store :: DataStore
	end
	return {
		name = name,
		get = function(key: string): (boolean, any)
			local ok, value = retried(function(): any
				return ds():GetAsync(key)
			end)
			return ok, value
		end,
		update = function(key: string, fn: (any) -> any, userId: number?): boolean
			local ok = retried(function(): boolean
				ds():UpdateAsync(key, function(old: any): (any, { number }?)
					local value = fn(old)
					if value == nil then
						return nil
					end
					return value, if userId then { userId } else nil
				end)
				return true
			end)
			return ok
		end,
		remove = function(key: string): boolean
			local ok = retried(function(): boolean
				ds():RemoveAsync(key)
				return true
			end)
			return ok
		end,
		failNext = nil,
		dump = nil,
	}
end

-- An in-memory port (Studio on ProfileStore.Mock, tests). Values are deep-copied in and out.
function StorePort.memory(name: string): Port
	local data: { [string]: any } = {}
	local fails = 0
	local function failing(): boolean
		if fails > 0 then
			fails -= 1
			return true
		end
		return false
	end
	return {
		name = name,
		get = function(key: string): (boolean, any)
			if failing() then
				return false, nil
			end
			return true, deepCopy(data[key])
		end,
		update = function(key: string, fn: (any) -> any, _userId: number?): boolean
			if failing() then
				return false
			end
			local value = fn(deepCopy(data[key]))
			if value ~= nil then
				data[key] = deepCopy(value)
			end
			return true
		end,
		remove = function(key: string): boolean
			if failing() then
				return false
			end
			data[key] = nil
			return true
		end,
		failNext = function(n: number)
			fails = math.max(0, math.floor(n))
		end,
		dump = function(): { [string]: any }
			return deepCopy(data)
		end,
	}
end

return StorePort
