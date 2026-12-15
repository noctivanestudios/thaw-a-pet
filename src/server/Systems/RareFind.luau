--!strict
-- Rare-find and rare-chase announcements (JUI-01; GAME_SPEC §11, §8 Spark; spec rev 45). The server
-- alone decides; clients only draw (RareFindController: banner, beacon).
--
-- * Find: every grant (Rewards.onGranted, whatever the release mode: an instant crack or a chase
--   catch) of a Mythic+ pet (rev 45 amendment: not S+) sends WorldFx("rareFind", payload) to all clients, once per
--   prize. The send is deferred, so the finder's own BlockCracked (fired by the granting caller right
--   after Rewards.grant) arrives first and their reveal card opens before the banner.
-- * Chase: Catch marks a Mythic+ runner (attribute RareChase, the beacon) and sends
--   WorldFx("rareChase", payload) once per prize; a re-thaw of the same pet is not announced again.
-- The payload (Logic/RareFindLogic.payload) never carries the Spark grade.
-- * Spec rev 158 (owner 2026-12-09: no info about events from zones the player has not unlocked): both go
--   only to the players who have the prize's zone (`prize.biome`; a Great Ice prize or a pet released in
--   the Heartwood also needs the Heartwood open), Logic/EventGate.sees; was every client.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)
local GreatIceConfig = require(ReplicatedStorage.Shared.Config.GreatIce)
local EventGate = require(ReplicatedStorage.Shared.Logic.EventGate)
local RareFindLogic = require(ReplicatedStorage.Shared.Logic.RareFindLogic)
local ZoneLogic = require(ReplicatedStorage.Shared.Logic.ZoneLogic)
local PlayerData = require(script.Parent.Parent.Data.PlayerData)
local Rewards = require(script.Parent.Rewards)

local RareFind = {}

export type Sink = (kind: RareFindLogic.Kind, payload: RareFindLogic.Payload, zone: string?, area: string?) -> ()

-- Spec rev 158: one send to each player who has the prize's place (EventGate.sees; was FireAllClients).
local function broadcast(kind: RareFindLogic.Kind, payload: RareFindLogic.Payload, zone: string?, area: string?)
	for _, p in Players:GetPlayers() do
		-- owner 2026-12-09: the Mythic+ find banner stays server-wide (a glimpse of what lies ahead); only
		-- the chase banner, an invitation to come and watch, is gated by the zone
		if kind == "rareFind" or EventGate.sees(PlayerData.get(p), zone, area) then
			Net.event("WorldFx"):FireClient(p, kind, payload)
		end
	end
end

-- The prize's place (spec rev 158): its zone, and the Heartwood for a Great Ice prize or a pet released
-- there.
function RareFind.placeOf(prize: Rewards.Prize): (string?, string?)
	local area: string? = nil
	if prize.src == GreatIceConfig.SRC then
		area = EventGate.INNER
	elseif typeof(prize.at) == "Vector3" then
		area = ZoneLogic.partAt(prize.at :: Vector3)
	end
	return prize.biome, area
end

local sink: Sink = broadcast
local announced: { [string]: number } = {} -- kind:prize id -> os.clock()
-- s; a prize lives at most a few minutes per cycle (chase, re-frozen window, re-thaw). Rev 139: the window
-- grows to 270 s for a Divine in a Titan block (was 90 s), so two cycles of the rarest prize can pass 15
-- min; 30 min keeps one banner per prize.
local KEEP = 1800

-- True the first time `key` is announced.
local function once(key: string): boolean
	local now = os.clock()
	for k, at in announced do
		if now - at > KEEP then
			announced[k] = nil
		end
	end
	if announced[key] then
		return false
	end
	announced[key] = now
	return true
end

local function payloadOf(prize: Rewards.Prize): RareFindLogic.Payload
	return RareFindLogic.payload(
		prize.id,
		prize.owner.UserId,
		prize.owner.DisplayName,
		prize.roll.sp,
		prize.roll.rarity
	)
end

-- A granted prize: announced when Mythic+. Returns whether it was sent.
function RareFind.found(prize: Rewards.Prize): boolean
	local record = prize.record
	local sk = if type(record) == "table" then record.sk else nil
	if not RareFindLogic.isFind(prize.roll.rarity, sk) then
		return false
	end
	if not once(`rareFind:{prize.id}`) then
		return false
	end
	local send, payload = sink, payloadOf(prize)
	local zone, area = RareFind.placeOf(prize)
	task.defer(function()
		send("rareFind", payload, zone, area)
	end)
	return true
end

-- A runner released for `prize` (Catch): a Mythic+ one gets the beacon mark and one announcement.
function RareFind.chase(prize: Rewards.Prize, part: BasePart): boolean
	if not RareFindLogic.isChase(prize.roll.rarity) then
		return false
	end
	part:SetAttribute("RareChase", true)
	if once(`rareChase:{prize.id}`) then
		local zone, area = RareFind.placeOf(prize)
		sink("rareChase", payloadOf(prize), zone, area)
	end
	return true
end

-- Engine tests: capture the sends instead of broadcasting (nil restores the broadcast). Returns the
-- sink it replaced.
function RareFind.setSink(fn: Sink?): Sink
	local before = sink
	sink = fn or broadcast
	return before
end

function RareFind.start()
	Rewards.onGranted(function(prize: Rewards.Prize)
		RareFind.found(prize)
	end)
end

return RareFind
