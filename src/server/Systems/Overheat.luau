--!strict
-- Overheat on the server (GAME_SPEC R42, R44, R45, §3 Overheat and tool power, §12; spec rev 106, rev
-- 114; OVH-01, OVH-04, OVH-05). The meter itself is Logic/OverheatLogic inside TraceLogic's state, stepped
-- by Systems/Ice's replay of the player's beam samples; this module owns what lives beside it:
--
-- * the attempt's tool (`toolFor`: the zone's capacity, the R45 band, the player's six stats, fixed at
--   the attempt's start). The stats come from one source (`setStatsSource`; neutral until part C, OVH-03,
--   sets it from the Upgrades rows, talents, huddles and Frost aura); QA may override them (`qaStats`);
-- * cooldowns, per player and block (`cooling`, COOLDOWN 4 s): only that block, every other one is open
--   at once; refused "cooldown" on TraceBegin (rev 128: no Thaw Charge);
-- * the overheat's notices (`fail`): Notify("overheat", blockId, cooldownUntil) to the player, player
--   attribute `Overheated` and block attribute `Restored` (server times, for everyone's effects), and
--   ThawOverheat; at a crack (`cracked`) ThawHeat and, for a last layer burst in Overdrive, Power.burst.
--
-- Ice requires this module; it requires Ice and QA only in `start` (Ice -> Overheat at load).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Net = require(ReplicatedStorage.Shared.Net)
local OverheatLogic = require(ReplicatedStorage.Shared.Logic.OverheatLogic)
local TraceLogic = require(ReplicatedStorage.Shared.Logic.TraceLogic)
local Analytics = require(script.Parent.Parent.Analytics)
local Power = require(script.Parent.Power)

local Overheat = {}

Overheat.COOLDOWN = OverheatLogic.COOLDOWN

-- The tool stats source (R44): fn(player) -> OverheatLogic.Stats. Neutral until OVH-03 sets it.
local statsSource: ((Player) -> OverheatLogic.Stats)? = nil
-- QA overrides per player (Studio only, through the QA commands below)
local qaStats: { [Player]: OverheatLogic.Stats? } = {}
-- player -> block id -> os.clock() until which that player may not begin the block
local cooldowns: { [Player]: { [string]: number } } = {}

-- OVH-03 (part C) sets the source of the four tool stats (Upgrades rows, talents, huddles, Frost aura;
-- OverheatLogic.stats combines and caps them). One source; a second call replaces it.
function Overheat.setStatsSource(fn: ((Player) -> OverheatLogic.Stats)?)
	statsSource = fn
end

-- The player's tool stats now (QA override, else the source, else neutral).
function Overheat.statsOf(player: Player): OverheatLogic.Stats
	local qa = qaStats[player]
	if qa then
		return qa
	end
	if statsSource then
		local ok, st = pcall(statsSource, player)
		if ok and type(st) == "table" then
			return OverheatLogic.stats({ rows = st :: any })
		end
	end
	return OverheatLogic.none()
end

-- One attempt's tool (fixed at its start, R42): the block's zone and kind, the power ratio of the thaw
-- (R45, the server's own Heat), the player's stats, and whether the melt is shared (co-thaw, Core Ice).
function Overheat.toolFor(
	player: Player,
	zone: string,
	kind: string,
	ratio: number,
	shared: boolean
): OverheatLogic.Tool
	return OverheatLogic.tool({
		zone = zone,
		kind = kind,
		ratio = ratio,
		stats = Overheat.statsOf(player),
		shared = shared,
	})
end

-- Whether the player waits on `blockId` (os.clock() until, else nil).
function Overheat.cooling(player: Player, blockId: string): number?
	local list = cooldowns[player]
	local untilAt = list and list[blockId]
	if untilAt and os.clock() < untilAt then
		return untilAt
	end
	if list and untilAt then
		list[blockId] = nil
	end
	return nil
end

function Overheat.dropBlock(blockId: string)
	for _, list in cooldowns do
		list[blockId] = nil
	end
end

export type Failure = {
	blockId: string,
	zone: string,
	cls: string,
	mode: string,
	progress: number, -- the attempt's melted share at the overheat (0..1)
	part: BasePart?, -- the block (attribute Restored when the ice restores for everyone)
	restores: boolean, -- the ice restores (the reserver's overheat; a helper's does not)
}

-- The tool overheated (R42): the player waits COOLDOWN s on that block, and everyone sees the steam (player attribute) and, when the ice restores, the
-- frost re-forming (block attribute). Notify "overheat" ends the player's Thaw focus. Returns the
-- cooldown's end as server time.
function Overheat.fail(player: Player, f: Failure): number
	local now = os.clock()
	local list = cooldowns[player] or {}
	cooldowns[player] = list
	list[f.blockId] = now + Overheat.COOLDOWN
	local serverNow = Workspace:GetServerTimeNow()
	local untilAt = serverNow + Overheat.COOLDOWN
	if player.Parent == Players then
		player:SetAttribute("Overheated", serverNow)
		Net.event("Notify"):FireClient(player, "overheat", f.blockId, untilAt)
	end
	if f.restores and f.part then
		f.part:SetAttribute("Restored", serverNow)
	end
	Analytics.custom(player, "ThawOverheat", math.floor(f.progress * 100 + 0.5), { f.zone, f.cls, f.mode })
	return untilAt
end

-- A crack by `player` (R42 §12): ThawHeat with the attempt's peak meter % in zones 2-8 (a block with a
-- meter: not brittle or shatter, not Core Ice), and the Forge achievement's burst (OVH-02-AC7: the last
-- layer burst in Overdrive, Power.burst).
function Overheat.cracked(player: Player, blockId: string, zone: string, cls: string, s: TraceLogic.State?)
	Overheat.dropBlock(blockId)
	if not s then
		return
	end
	local meter = s.meter
	if meter then
		Analytics.custom(player, "ThawHeat", math.floor(meter.peak / meter.cap * 100 + 0.5), { zone, s.mode, cls })
	end
	if s.odLast then
		Power.burst(player, zone)
	end
end

-- QA (Studio, allowlist): the stats override of a player (nil clears it).
function Overheat.setQaStats(player: Player, st: OverheatLogic.Stats?)
	qaStats[player] = st
end

-- The player's cooldowns left (seconds, per block id) (QA `overheat`).
function Overheat.stateOf(player: Player): { [string]: any }
	local now = os.clock()
	local cool: { [string]: number } = {}
	local list: { [string]: number } = cooldowns[player] or {}
	for id, t in list do
		if t > now then
			cool[id] = math.floor((t - now) * 10 + 0.5) / 10
		end
	end
	return {
		cooldowns = cool,
		stats = Overheat.statsOf(player),
		qa = qaStats[player] ~= nil,
	}
end

function Overheat.start()
	Players.PlayerRemoving:Connect(function(player)
		cooldowns[player] = nil
		qaStats[player] = nil
	end)
	local Ice = require(script.Parent.Ice) :: any
	local QA = require(script.Parent.QA) :: any
	local function target(userId: any): Player?
		local p = if type(userId) == "number" then Players:GetPlayerByUserId(userId) else Players:GetPlayers()[1]
		if not p or not QA.allowed(true, p.UserId) then
			return nil
		end
		return p
	end
	QA.register(
		"heat",
		"heat(userId?, percent) set the meter of the player's attempt to percent of its capacity (OVH-01)",
		function(userId: any, percent: any): any
			local p = target(userId)
			local _, s = Ice.attemptOf(p)
			local meter = s and s.meter
			if not p or not meter or type(percent) ~= "number" or percent ~= percent then
				return nil
			end
			meter.heat = math.clamp(percent, 0, 100) / 100 * meter.cap
			meter.peak = math.max(meter.peak, meter.heat)
			Ice.resync(p)
			return { heat = meter.heat, cap = meter.cap }
		end
	)
	QA.register(
		"overheat",
		"overheat(userId?) the player's meter, tool stats, cooldowns (OVH-01)",
		function(userId: any): any
			local p = target(userId)
			if not p then
				return nil
			end
			local block, s = Ice.attemptOf(p)
			local out = Overheat.stateOf(p)
			out.blockId = if block then block.id else nil
			out.tool = if s then s.tool else nil
			out.mode = if s then s.mode else nil
			out.meter = if s then OverheatLogic.snapshot(s.meter) else nil
			return out
		end
	)
	QA.register(
		"toolStats",
		"toolStats(userId?, { cooling, limit, emergency, mastery }?) override the six tool stats from the next attempt; nil clears (OVH-01)",
		function(userId: any, st: any): any
			local p = target(userId)
			if not p then
				return nil
			end
			Overheat.setQaStats(p, if type(st) == "table" then OverheatLogic.stats({ rows = st }) else nil)
			return Overheat.statsOf(p)
		end
	)
end

return Overheat
