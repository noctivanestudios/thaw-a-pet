--!strict
-- The stores of one data channel (spec rev 164, ADM-01): "dev" (Studio and test places) or "prod" (the live
-- game). Names come from the game's own Data/Stores, so the console reads and writes exactly what the game
-- does. Studio with the Workspace attribute AdminMock = true uses in-memory stores (UI checks without data).

local MemoryStoreService = game:GetService("MemoryStoreService")
local MessagingService = game:GetService("MessagingService")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local ProfileStore = require(ServerScriptService.ServerPackages.ProfileStore)
local KillStore = require(ServerScriptService.GameData.KillStore)
local Stores = require(ServerScriptService.GameData.Stores)
local StorePort = require(ServerScriptService.GameData.StorePort)
local Template = require(ServerScriptService.GameData.Template)

local Channels = {}

Channels.MOCK = RunService:IsStudio() and Workspace:GetAttribute("AdminMock") == true

export type Channel = {
	id: string,
	names: Stores.Names,
	profiles: any, -- ProfileStore (its .Mock in mock mode)
	journal: StorePort.Port,
	security: StorePort.Port,
	trades: StorePort.Port,
	staff: StorePort.Port,
	petReg: StorePort.Port,
	admin: StorePort.Port,
	bans: StorePort.Port,
	liveOps: StorePort.Port,
	-- spec rev 166 (SAFE-05): the kill switch mirror (MemoryStore hash map ThawPet_<ch>_Live, key `kill`)
	killMirror: KillStore.Mirror,
	killMirrorRead: KillStore.MirrorRead,
	publish: (data: { [string]: any }) -> (boolean, string?),
	server: (job: string) -> any,
	servers: () -> (boolean, { { key: string, value: any } }),
}

local cache: { [string]: Channel } = {}

local function port(name: string): StorePort.Port
	return if Channels.MOCK then StorePort.memory(name) else StorePort.dataStore(name)
end

function Channels.get(id: string): Channel
	local existing = cache[id]
	if existing then
		return existing
	end
	local names = Stores.names(id)
	local store: any = ProfileStore.New(names.profiles, Template)
	local killMirror: KillStore.Mirror, killMirrorRead: KillStore.MirrorRead
	if Channels.MOCK then
		killMirror, killMirrorRead = KillStore.memoryMirror()
	else
		local opened, map = pcall(function(): MemoryStoreHashMap
			return MemoryStoreService:GetHashMap(names.live)
		end)
		if opened then
			killMirror, killMirrorRead = KillStore.mirrorTo(map)
		else
			local why = `no hash map: {map}`
			killMirror = function(_record: any): (boolean, string?)
				return false, why
			end
			killMirrorRead = function(): (boolean, any)
				return false, why
			end
		end
	end
	local ch: Channel = {
		id = id,
		names = names,
		profiles = if Channels.MOCK then store.Mock else store,
		journal = port(names.journal),
		security = port(names.security),
		trades = port(names.trades),
		staff = port(names.staff),
		petReg = port(names.petReg),
		admin = port(names.admin),
		bans = port(names.bans),
		liveOps = port(names.liveOps),
		killMirror = killMirror,
		killMirrorRead = killMirrorRead,
		-- a ping to every game server of the channel (MessagingService, best effort; the stores stay the
		-- source of truth and the servers poll them)
		publish = function(data: { [string]: any }): (boolean, string?)
			if Channels.MOCK then
				return true, nil
			end
			local ok, err = pcall(function()
				MessagingService:PublishAsync(names.topic, data)
			end)
			return ok, if ok then nil else tostring(err)
		end,
		-- the running game servers (Systems/LiveOps heartbeats, MemoryStore hash map)
		server = function(job: string): any
			if Channels.MOCK or job == "" then
				return nil
			end
			local ok, value = pcall(function()
				return MemoryStoreService:GetHashMap(names.servers):GetAsync(job)
			end)
			return if ok then value else nil
		end,
		servers = function(): (boolean, { { key: string, value: any } })
			if Channels.MOCK then
				return true, {}
			end
			local out = {}
			local ok, err = pcall(function()
				local pages = MemoryStoreService:GetHashMap(names.servers):ListItemsAsync(200)
				for _ = 1, 5 do
					for _, entry in pages:GetCurrentPage() do
						table.insert(out, { key = entry.key, value = entry.value })
					end
					if pages.IsFinished then
						break
					end
					pages:AdvanceToNextPageAsync()
				end
			end)
			if not ok then
				warn(`[Admin] server list failed: {err}`)
			end
			return ok, out
		end,
	}
	cache[id] = ch
	return ch
end

return Channels
