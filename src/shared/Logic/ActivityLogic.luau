--!strict
-- Active play (GAME_SPEC R8 rev 150; owner 2026-12-08, design/owner-input/2026-12-08-afk-zone-unlock.md: AFK
-- farming stays, active play pays more; AFK income unchanged, no penalty, not sold). Pure: no Instances, no
-- services. Numbers: EconomyData `activity` (tools/sim/economy_model.mjs reads the same block).
--
--   * Each own catch (Systems/Catch.onCaught) sets the player's active end to now + WINDOW (refreshed by the
--     next catch, never stacked). The server keeps the end in session state (Systems/Perks); no remote sets it.
--   * While now < the end, and once the player holds FROM (Amber Quarry: the guided Birch start keeps its
--     pacing), the exhibit's collector accrues at MULT x its income (Systems/Exhibit). Only the accrual and
--     its shown rate: Bestiary milestones, Core Ice shares and the away cap keep the steady income
--     (the Daily reward also did until spec rev 168 removed it).
--   * It counts inside the x6 coin multiplier cap (§6): the factor is at most COIN_MULT_CAP / the player's
--     capped coin multiplier, so a player already at the cap gets nothing and the §6 maximum income factor
--     (x24, tools/sim/economy_sim.mjs G4) holds. The chip shows only while the factor is above 1.

local EconomyData = require(script.Parent.Parent.Config.EconomyData) :: any
local Economy = require(script.Parent.Parent.Config.Economy)

local ActivityLogic = {}

local DATA = EconomyData.activity or {}
ActivityLogic.MULT = (tonumber(DATA.mult) or 1) :: number
ActivityLogic.WINDOW = (tonumber(DATA.window) or 0) :: number
ActivityLogic.FROM = (if type(DATA.from) == "string" then DATA.from else nil) :: string?

local function finite(v: any): boolean
	return type(v) == "number" and v == v and v > -math.huge and v < math.huge
end

-- The active end after a catch at `now` (os.time seconds).
function ActivityLogic.untilAfter(now: number): number
	return if finite(now) then now + ActivityLogic.WINDOW else 0
end

-- Whether the profile's zones let active play count (FROM unlocked; no FROM: always).
function ActivityLogic.eligible(zones: any): boolean
	local from = ActivityLogic.FROM
	if from == nil then
		return true
	end
	return type(zones) == "table" and zones[from] == true
end

-- Whether active play runs at `now` for an end `untilAt` (0 or nil: none).
function ActivityLogic.running(untilAt: any, now: number): boolean
	return finite(untilAt) and finite(now) and now < untilAt
end

-- The factor active play may give a player whose (capped) coin multiplier is `coinMult` (nil: 1): MULT,
-- or less so the product stays within Economy.COIN_MULT_CAP; never below 1.
function ActivityLogic.room(coinMult: number?, incomeMult: number?): number
	local m = if coinMult ~= nil and finite(coinMult) and coinMult > 0 then coinMult else 1
	local room = Economy.COIN_MULT_CAP / m
	-- Live Income can exhaust the exhibit ceiling before the Coin cap is reached.
	if incomeMult and finite(incomeMult) and incomeMult > 0 then
		room = math.min(room, Economy.INCOME_MULT_CAP / incomeMult)
	end
	return math.clamp(room, 1, math.max(1, ActivityLogic.MULT))
end

-- The exhibit accrual's factor: `room(coinMult)` while running and eligible, else 1.
function ActivityLogic.factor(untilAt: any, now: number, zones: any, coinMult: number?, incomeMult: number?): number
	if ActivityLogic.running(untilAt, now) and ActivityLogic.eligible(zones) then
		return ActivityLogic.room(coinMult, incomeMult)
	end
	return 1
end

-- Seconds of active play a catch at `now` adds to a session tally, given the previous catch at `last` (nil:
-- none yet): the previous window up to this catch, at most WINDOW. The leave adds `tail(last, now)`.
function ActivityLogic.tail(last: number?, now: number): number
	if last == nil or not finite(last) or not finite(now) then
		return 0
	end
	return math.clamp(now - last, 0, ActivityLogic.WINDOW)
end

return ActivityLogic
