--!strict
-- Pure helpers shared by the once-per-UTC-day and income-based amounts: UTC day boundaries (the VIP
-- daily reward, Logic/ShopLogic and Systems/VipDaily), the 2-significant-digit rounding that makes a
-- short number the exact amount (VIP daily, Coin Packs, Field Note Coins) and the steady income without
-- timed boosts (Systems/SteadyIncome). Spec rev 168 (owner 2026-12-10: "Ще прибери daily нагороди",
-- also remove the daily rewards): the free daily reward is gone (its cycle, ladder, card snapshot and
-- tiles with it); these helpers stay because the systems above read them.

local Economy = require(script.Parent.Parent.Config.Economy)
local Modifiers = require(script.Parent.Parent.Config.Modifiers)

local DailyLogic = {}

local function positive(x: any): number
	return if type(x) == "number" and x == x and x > 0 and x < math.huge then x else 0
end

function DailyLogic.utcDay(t: number): number
	return math.floor(t / 86400)
end

-- True when no claim was made on the UTC day of `now`.
function DailyLogic.canClaim(lastClaim: number, now: number): boolean
	return lastClaim <= 0 or DailyLogic.utcDay(now) > DailyLogic.utcDay(lastClaim)
end

-- Round to 2 significant digits, half up (41,234 -> 41,000; 1,250 -> 1,300), so a card's short number
-- (41K, 1.3K) is the exact amount paid. 0 for anything but a positive finite number.
-- Offer minimums round up so the displayed amount never undershoots the floor.
function DailyLogic.nice(n: number, roundUp: boolean?): number
	local v = positive(n)
	if v == 0 then
		return 0
	end
	local step = 1
	while v >= 100 * step do
		step *= 10
	end
	local units = if roundUp then math.ceil(v / step) else math.floor(v / step + 0.5)
	return math.min(units * step, Economy.MAX_COINS)
end

-- Perk flags without the timed ones (Modifiers sources "boost" and "event": Income Rush, festival).
-- The VIP daily reward and the Coin Packs pay from the steady income, so waiting for or buying a boost
-- first never pays.
function DailyLogic.steadyFlags(flags: { [string]: any }?): { [string]: any }
	local out: { [string]: any } = if flags then table.clone(flags) else {}
	out.live = nil -- time-limited server boosts are outside the static modifier list
	for _, m in Modifiers.list do
		if m.source == "boost" or m.source == "event" then
			out[m.when] = nil
		end
	end
	return out
end

-- The exhibit income with the steady multiplier in place of the current one: `incomePerSecond` (the
-- HUD IncomePerSec) x steadyMult / currentMult. 0 when any input is missing, 0 or not finite.
function DailyLogic.steadyIncome(incomePerSecond: number, currentMult: number, steadyMult: number): number
	local ips, current, steady = positive(incomePerSecond), positive(currentMult), positive(steadyMult)
	if ips == 0 or current == 0 then
		return 0
	end
	return ips * steady / current
end

return DailyLogic
