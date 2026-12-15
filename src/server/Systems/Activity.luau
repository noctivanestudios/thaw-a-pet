--!strict
-- Active play (GAME_SPEC R8 rev 150; owner 2026-12-08, design/owner-input/2026-12-08-afk-zone-unlock.md: "AFK
-- farming is OK ... but the player must be pushed towards more active play"; AFK income unchanged, no penalty,
-- not sold). Each own catch (Catch.onCaught, after a successful grant) sets the player's active end to now +
-- ActivityLogic.WINDOW in Perks (session only, never saved; no remote can set it). Systems/Exhibit accrues the
-- collector at ActivityLogic.MULT x income while it runs, from Amber Quarry on. The end goes to the owner's
-- client in the state (`activeUntil`, 0 when none or not yet eligible) for the HUD boost chip
-- (Controllers/FestivalController, Logic/ShopLogic.boostChips). At leave, `ActivePlay` logs the share of the
-- session under it (§12).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ActivityLogic = require(ReplicatedStorage.Shared.Logic.ActivityLogic)
local PlayerData = require(script.Parent.Parent.Data.PlayerData)
local Analytics = require(script.Parent.Parent.Analytics)
local Perks = require(script.Parent.Perks)
local Sync = require(script.Parent.Sync)
local Catch = require(script.Parent.Catch)
local Exhibit = require(script.Parent.Exhibit)
local QA = require(script.Parent.QA)

local Activity = {}

-- session tallies for ActivePlay (os.time): the last eligible catch, active seconds, when eligibility began
local lastCatch: { [Player]: number } = {}
local activeSeconds: { [Player]: number } = {}
local eligibleSince: { [Player]: number } = {}

local function eligible(player: Player): boolean
	local profile = PlayerData.get(player)
	return profile ~= nil and ActivityLogic.eligible(profile.zones)
end

-- A catch by `player` at `now` (os.time; Catch.onCaught, QA): starts or refreshes active play. Returns true
-- when it set an end.
function Activity.note(player: Player, now: number?): boolean
	if not PlayerData.get(player) then
		return false
	end
	local t = now or os.time()
	Perks.setActiveUntil(player, ActivityLogic.untilAfter(t))
	if eligible(player) then
		if eligibleSince[player] == nil then
			eligibleSince[player] = t
		end
		activeSeconds[player] = (activeSeconds[player] or 0) + ActivityLogic.tail(lastCatch[player], t)
		lastCatch[player] = t
	end
	Sync.markDirty(player)
	return true
end

-- The end the client draws the chip from: 0 when none runs, the player is not eligible yet or its coin
-- multiplier leaves no room (the chip shows only when the exhibit really earns more).
function Activity.untilFor(player: Player): number
	return if Exhibit.activeFactor(player) > 1 then Perks.activeUntil(player) else 0
end

-- For checks: where the player stands.
function Activity.state(player: Player): { [string]: any }
	local profile = PlayerData.get(player)
	local untilAt = Perks.activeUntil(player)
	return {
		untilAt = untilAt,
		left = math.max(0, untilAt - os.time()),
		eligible = eligible(player),
		factor = if profile then Exhibit.activeFactor(player) else 1,
		seconds = activeSeconds[player] or 0,
		lastCatch = lastCatch[player],
	}
end

-- ActivePlay at leave: the share of the eligible session under active play (nothing before eligibility).
local function logLeave(player: Player)
	local since = eligibleSince[player]
	if since == nil then
		return
	end
	local now = os.time()
	local active = (activeSeconds[player] or 0) + ActivityLogic.tail(lastCatch[player], now)
	local session = math.max(1, now - since)
	local profile = PlayerData.get(player)
	local zones = 0
	if profile and type(profile.zones) == "table" then
		for _, open in profile.zones do
			if open == true then
				zones += 1
			end
		end
	end
	local share = math.clamp(math.floor(100 * active / session + 0.5), 0, 100)
	Analytics.custom(player, "ActivePlay", share, { tostring(math.floor(session / 60)), tostring(zones) })
end

function Activity.start()
	Catch.onCaught(function(player: Player, _info: any)
		Activity.note(player)
	end)
	Sync.addProvider(function(player: Player, state: { [string]: any })
		local factor = Exhibit.activityForSync(player)
		state.activeUntil = if factor > 1 then Perks.activeUntil(player) else 0
		-- spec rev 158: the factor now, for the chip's tip ("Exhibit income x1.25"; less near the coin cap)
		state.activeMult = factor
	end)
	Players.PlayerRemoving:Connect(function(player)
		pcall(logLeave, player)
		lastCatch[player] = nil
		activeSeconds[player] = nil
		eligibleSince[player] = nil
	end)
	QA.register(
		"activity",
		"activity(userId, 'on'|'off'|'state') start or end active play as if the player caught now, or read it (rev 150)",
		function(userId, action)
			local p = if type(userId) == "number" then Players:GetPlayerByUserId(userId) else Players:GetPlayers()[1]
			if not p or not QA.allowed(true, p.UserId) then
				return nil
			end
			if action == "on" then
				Activity.note(p)
			elseif action == "off" then
				Perks.setActiveUntil(p, 0)
				Sync.markDirty(p)
			end
			return Activity.state(p)
		end
	)
end

return Activity
