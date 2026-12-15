--!strict
-- Sends each player a read-only view of their profile. Small fields go as one throttled "state"
-- snapshot (with derived numbers such as thaw speed and slot count); the pet collection goes as
-- incremental ops so a thaw sends one record instead of 500 (GAME_SPEC §4 Data).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)
local EconomyLogic = require(ReplicatedStorage.Shared.Logic.EconomyLogic)
local ThawAssist = require(ReplicatedStorage.Shared.Logic.ThawAssist)
local Provenance = require(script.Parent.Parent.Data.PetProvenance)
local PlayerData = require(script.Parent.Parent.Data.PlayerData)
local Guard = require(script.Parent.Parent.Net.Guard)
local Perks = require(script.Parent.Perks)

local Sync = {}

local THROTTLE = 0.15

local dirty: { [Player]: boolean } = {}
type GrantNotice = { kind: string, payload: { [string]: any } }
local joining: { [Player]: { GrantNotice } } = {}
local listening: { [Player]: boolean } = {}

-- Only the current session's new grants. Client listeners connect in init, before GetProfile.
-- Retrying that request must never replay the same unlocks or change the profile.
function Sync.reward(player: Player, kind: string, payload: { [string]: any }, loadOnly: boolean?)
	if player.Parent ~= Players then
		return
	end
	if listening[player] then
		if not loadOnly then
			Net.event("Notify"):FireClient(player, kind, payload)
		end
	else
		local list = joining[player] or {}
		joining[player] = list
		table.insert(list, { kind = kind, payload = payload })
	end
end

local extras: { (Player, { [string]: any }) -> () } = {}

-- Systems add their own derived fields (base id, album bonus, income/s) to the snapshot.
function Sync.addProvider(provider: (Player, { [string]: any }) -> ())
	table.insert(extras, provider)
end

local function copyShallow(t: { [any]: any }): { [any]: any }
	return table.clone(t)
end

function Sync.snapshot(player: Player): { [string]: any }?
	local profile = PlayerData.get(player)
	if not profile then
		return nil
	end
	local perks = Perks.get(player)
	local policy = Perks.policy(player)
	local festivalUntil, festivalBy = Perks.festivalInfo()
	local state: { [string]: any } = {
		coins = profile.coins,
		heater = profile.heater,
		boots = profile.boots,
		net = profile.net,
		beam = profile.beam,
		-- rev 106 (OVH-03): the tool row levels (the Upgrades rows; the stats themselves reach the client
		-- in each attempt's traceSync tool)
		cooling = profile.cooling,
		capacity = profile.capacity,
		slotsBought = profile.slotsBought,
		exhibit = copyShallow(profile.exhibit),
		followers = table.clone(profile.followers), -- rev 60 (R40): follow order
		followSlots = profile.followSlots,
		zones = copyShallow(profile.zones),
		album = profile.album,
		milestones = copyShallow(profile.milestones),
		stats = copyShallow(profile.stats),
		boosts = copyShallow(profile.boosts),
		collector = copyShallow(profile.collector),
		oneTime = copyShallow(profile.oneTime),
		vip = copyShallow(profile.vip),
		tradeHistory = profile.tradeHistory,
		settings = copyShallow(profile.settings),
		ftue = copyShallow(profile.ftue),
		perks = perks,
		policy = { restrictedRandom = policy.restrictedRandom, paidTrading = policy.paidTrading },
		-- rev 69: the R14 speed factor and the line width, the same numbers as Ice.speedFor and
		-- Ice.widthFor (the client derives each block's thaw, IceLogic.thawFromAttributes)
		speed = EconomyLogic.speedFactor(perks),
		width = EconomyLogic.lineWidth(profile.beam, perks),
		-- rev 66 trace stats (Logic/ThawAssist; the server applies the same at a reservation)
		trace = ThawAssist.snapshot(ThawAssist.player(perks)),
		slots = EconomyLogic.slotCount(profile.slotsBought, perks),
		festivalUntil = festivalUntil,
		festivalBy = festivalBy,
		serverTime = os.time(),
	}
	for _, provider in extras do
		local ok, err = pcall(function()
			provider(player, state)
		end)
		if not ok then
			warn(`[Sync] provider failed: {err}`)
		end
	end
	return state
end

function Sync.markDirty(player: Player)
	if dirty[player] then
		return
	end
	dirty[player] = true
	task.delay(THROTTLE, function()
		dirty[player] = nil
		if player.Parent ~= Players then
			return
		end
		local state = Sync.snapshot(player)
		if state then
			Net.event("StateSync"):FireClient(player, state)
		end
	end)
end

function Sync.markAllDirty()
	for _, player in Players:GetPlayers() do
		Sync.markDirty(player)
	end
end

function Sync.petAdded(player: Player, record: any)
	Net.event("PetsSync"):FireClient(player, "add", Provenance.public(record))
end

function Sync.petRemoved(player: Player, petId: string)
	Net.event("PetsSync"):FireClient(player, "remove", petId)
end

-- One op for a bulk release (up to 100 ids) instead of one event per pet.
function Sync.petsRemoved(player: Player, petIds: { string })
	Net.event("PetsSync"):FireClient(player, "removeMany", petIds)
end

function Sync.petUpdated(player: Player, record: any)
	Net.event("PetsSync"):FireClient(player, "update", Provenance.public(record))
end

function Sync.petsFull(player: Player)
	local profile = PlayerData.get(player)
	if profile then
		Net.event("PetsSync"):FireClient(player, "full", Provenance.publicPets(profile.pets))
	end
end

function Sync.start()
	Players.PlayerRemoving:Connect(function(player)
		joining[player] = nil
		listening[player] = nil
	end)
	-- The client asks once after its controllers are ready; afterwards it only listens.
	-- SAFE-01: through Guard (Net/Contracts: 1 a second, burst 3, no arguments). Guard answers a second call
	-- while this one waits for the load nil and refuses it "busy" (one RemoteFunction call in flight per
	-- player and function; tests/SecurityContract.spec).
	Guard.onInvoke("GetProfile", function(player: Player): (any, string?)
		local deadline = os.clock() + 30
		while not PlayerData.isLoaded(player) and os.clock() < deadline and player.Parent == Players do
			task.wait(0.1)
		end
		local profile = PlayerData.get(player)
		if not profile then
			return nil
		end
		local recovered = PlayerData.recoveredVouchers(player)
		local notices = joining[player]
		joining[player] = nil
		listening[player] = true
		if notices then
			for _, notice in notices do
				Net.event("Notify"):FireClient(player, notice.kind, notice.payload)
			end
		end
		return {
			state = Sync.snapshot(player),
			pets = Provenance.publicPets(profile.pets),
			recoveredItems = if recovered then #recovered else nil,
			recoveredKey = if recovered and #recovered == 1 then recovered[1] else nil,
		}
	end)
	Perks.onChanged(function(player: Player?)
		if player then
			Sync.markDirty(player)
		else
			Sync.markAllDirty()
		end
	end)
end

return Sync
