--!strict
-- Heat (GAME_SPEC R18 and §3 Heat, spec rev 90; owner 2026-12-05): one power number, many sources.
--
--   Heat = floor(heater heat x (1 + bonus))
--   bonus = min(EconomyData heat.cap, pets + research)
--     pets: the counting Heat talents (on show) and active Heat huddles (following), summed and capped
--           per kind like every talent kind (Logic/BonusLogic totals.heat, talents.caps.heat)
--     research: EconomyData heat.research x the Bestiary research level (0..4)
--
-- Paid boosts (Double Heat, Heat Rush) and Thaw Speed never count as Heat: they speed the thaw (R14).
-- Heat is the R18 gate (a block needs zone heat x its class need). Rev 124 (owner 2026-12-06: "Heat only
-- decides which blocks are open"): above a block's full-speed heat more Heat no longer melts faster;
-- below it (a class the bonus opened a heater early) the R14 melt is (Heat / full-speed heat)^0.6
-- (Logic/EconomyLogic.heatFactor, IceLogic.thaw). The strong-tool ease from P = 4 (ThawAssist) and the
-- R45 brittle / shatter bands still follow Heat.
--
-- Why the cap stays below +200 %: heaters climb x3 or x3.33 a tier and a zone's base heat is its own
-- heater's heat, so heater k-1 x (1 + cap) stays under zone k's Small need for any cap below +200 %:
-- no zone opens without its heater and no heater is skipped. Each other class (need x1.5 to x50) opens
-- at most one heater early.
--
-- The server (Systems/Heat) computes a player's Heat from the profile and publishes `heat` and
-- `heatBonus` in the state snapshot; clients read them with `fromState` and never send Heat. Pure: no
-- Instances, no services.

local Shared = script.Parent.Parent
local EconomyData = require(Shared.Config.EconomyData) :: any
local UiText = require(Shared.Config.UiText)
local Format = require(Shared.Format)
local IceLogic = require(script.Parent.IceLogic)

local HeatLogic = {}

local DATA = EconomyData.heat
assert(type(DATA) == "table", "EconomyData.heat missing")
HeatLogic.CAP = DATA.cap :: number
HeatLogic.RESEARCH = DATA.research :: number
assert(HeatLogic.CAP >= 0 and HeatLogic.CAP < 2, "EconomyData heat.cap must stay below +200 % (no heater skipped)")

local T = UiText.heat

local function finite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

-- The research part of the bonus at Bestiary research `level` (0..4; anything else counts as 0 or 4).
function HeatLogic.research(level: any): number
	local l = if finite(level) then math.clamp(math.floor(level), 0, #EconomyData.bestiary.research) else 0
	return l * HeatLogic.RESEARCH
end

-- The bonus (fraction): the pets' Heat total (BonusLogic totals.heat, already capped per kind) plus the
-- research part, at most HeatLogic.CAP.
function HeatLogic.bonus(pets: number?, level: any): number
	local p = if finite(pets) then math.max(pets :: number, 0) else 0
	return math.min(HeatLogic.CAP, p + HeatLogic.research(level))
end

-- A player's Heat for heater tier `tier` and `bonus` (clamped to 0..CAP): a whole number.
function HeatLogic.effective(tier: any, bonus: number?): number
	local t = if finite(tier) then tier else 1
	local b = if finite(bonus) then math.clamp(bonus :: number, 0, HeatLogic.CAP) else 0
	return math.floor(IceLogic.heaterHeat(t) * (1 + b) + 1e-6)
end

-- The client's Heat from the state snapshot: the server's `heat`, or the heater's heat before the first
-- snapshot carries it.
function HeatLogic.fromState(state: { [string]: any }?): number
	local s: { [string]: any } = state or {}
	local heat = s.heat
	if finite(heat) and heat > 0 then
		return heat
	end
	return IceLogic.heaterHeat(if finite(s.heater) then s.heater else 1)
end

-- The snapshot's bonus (fraction, 0..CAP; 0 when missing).
function HeatLogic.bonusFromState(state: { [string]: any }?): number
	local b = state and state.heatBonus
	return if finite(b) then math.clamp(b, 0, HeatLogic.CAP) else 0
end

-- The HUD Heat counter's number (spec rev 91): the block badge's format (Format.short), so the counter
-- reads "1.5K" where a badge says "Needs 1.5K Heat" (Format.coins would show "1,500").
function HeatLogic.hudText(heat: number): string
	return Format.short(heat)
end

-- One update of the HUD Heat counter from the state snapshot (`heat`, HeatLogic.fromState): the Heat
-- to show, its text, and whether the counter pops (it rose since `shown`; the first value never does,
-- a fall never does).
function HeatLogic.hudStep(shown: number?, state: { [string]: any }?): (number, string, boolean)
	local heat = HeatLogic.fromState(state)
	return heat, HeatLogic.hudText(heat), shown ~= nil and heat > shown
end

-- The block badge's text (R2): "Medium: Thawable", or "Medium: Needs 15 Heat".
function HeatLogic.badge(className: string, need: number, heat: number): string
	if heat >= need then
		return string.format(T.thawable, className)
	end
	return string.format(T.needs, className, Format.short(need))
end

-- The research Heat line (the Bestiary header): "Heat +10%", or "" at level 0.
function HeatLogic.researchLine(level: any): string
	local v = HeatLogic.research(level)
	if v <= 0 then
		return ""
	end
	return string.format(T.research, tostring(math.round(v * 100)))
end

return HeatLogic
