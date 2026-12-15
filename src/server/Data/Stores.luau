--!strict
-- Which DataStores this server writes. Development and production data never share a store
-- (C:/Noctivane/AGENTS.md). Studio always uses the dev channel; a published place must be listed,
-- otherwise the server refuses players instead of writing into the wrong store (RLT SRV-3).

local RunService = game:GetService("RunService")

local Stores = {}

-- Thaw a Pet! start place (experience 10780618639, group Noctivane Studios).
Stores.PRODUCTION_PLACE_IDS = { 91425961797923 } :: { number }
-- Published places allowed to run on development data.
Stores.DEVELOPMENT_PLACE_IDS = {} :: { number }

Stores.VERSION = "v1"

function Stores.isProduction(placeId: number): boolean
	return table.find(Stores.PRODUCTION_PLACE_IDS, placeId) ~= nil
end

function Stores.isKnown(placeId: number, isStudio: boolean): boolean
	return isStudio or Stores.isProduction(placeId) or table.find(Stores.DEVELOPMENT_PLACE_IDS, placeId) ~= nil
end

function Stores.channel(placeId: number, isStudio: boolean): string
	if isStudio then
		return "dev"
	end
	return if Stores.isProduction(placeId) then "prod" else "dev"
end

-- Both channels (spec rev 164: the admin console reads either one; the game writes only its own).
Stores.CHANNELS = { "dev", "prod" } :: { string }

export type Names = {
	profiles: string,
	trades: string,
	staff: string,
	petReg: string,
	-- spec rev 164 (ANL-01, ADM-01): the per-player journal and trade index, the admin audit log, bans,
	-- the live-ops record (all standard data stores; every per-player key holds the UserId, Data/JournalLogic)
	journal: string,
	admin: string,
	bans: string,
	liveOps: string,
	-- MemoryStore hash map of the running game servers (heartbeat; the admin console's server list)
	servers: string,
	-- spec rev 166 (SAFE-05): MemoryStore hash map of live state (key `kill`: the kill switch mirror)
	live: string,
	-- spec rev 166 (SAFE-03): suspicion records `S_<UserId>` and the `review` list (later SAFE-08..10 keys)
	security: string,
	-- MessagingService topic for live-ops, bans and kicks of this channel (Systems/LiveOps)
	topic: string,
}

-- Store names for a channel: player profiles, the trade ledger and (spec rev 164) the journal, admin,
-- bans and live-ops stores, the server list and the cross-server topic.
function Stores.names(channel: string): Names
	return {
		profiles = `ThawPet_{channel}_{Stores.VERSION}`,
		trades = `ThawPet_{channel}_Trades_{Stores.VERSION}`,
		staff = `ThawPet_{channel}_Staff_v1`,
		petReg = `ThawPet_{channel}_PetReg_v1`,
		journal = `ThawPet_{channel}_Journal_{Stores.VERSION}`,
		admin = `ThawPet_{channel}_Admin_{Stores.VERSION}`,
		bans = `ThawPet_{channel}_Bans_{Stores.VERSION}`,
		liveOps = `ThawPet_{channel}_LiveOps_{Stores.VERSION}`,
		servers = `ThawPet_{channel}_Servers`,
		live = `ThawPet_{channel}_Live`,
		security = `ThawPet_{channel}_Security_{Stores.VERSION}`,
		topic = `ThawPet_{channel}_Ops`,
	}
end

-- The profile key of a user (Data/PlayerData; the RTBF template `Player_{UserId}`).
function Stores.profileKey(userId: number): string
	return `Player_{userId}`
end

-- Which profile store a server plays on (Codex audit 2026-12-04 finding 1.5): "live" (the DataStore),
-- "mock" (ProfileStore.Mock: memory only, said out loud) or "wait" (Studio asked for live data and
-- ProfileStore's DataStore access check has not finished). Live servers always use the DataStore.
-- Studio uses the mock unless the Workspace attribute LiveDevData is true, and then only with
-- DataStore access (ProfileStore.DataStoreState "Access"): without it ProfileStore would quietly
-- keep the data in memory while the session looks live.
export type Mode = "live" | "mock" | "wait"
function Stores.mode(isStudio: boolean, liveDevData: boolean, dataStoreState: string?): Mode
	if not isStudio then
		return "live"
	elseif not liveDevData then
		return "mock"
	elseif dataStoreState == "Access" then
		return "live"
	elseif dataStoreState == nil or dataStoreState == "NotReady" then
		return "wait"
	end
	return "mock" -- "NoAccess", "NoInternet" or anything unknown
end

function Stores.current(): (Names, boolean, string)
	local isStudio = RunService:IsStudio()
	local channel = Stores.channel(game.PlaceId, isStudio)
	return Stores.names(channel), isStudio, channel
end

return Stores
