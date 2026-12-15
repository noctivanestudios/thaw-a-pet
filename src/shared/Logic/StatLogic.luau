--!strict
-- Pure stat computation (GAME_SPEC §4 Extension seams, ARC-01): a base value from the player's gear
-- plus every Config/Modifiers entry for that stat whose flag is set, then the stat's cap.
-- No Instances, no services.
--
-- Rev 55 pet bonuses (talents, huddles, follower skills; Logic/BonusLogic, Systems/Bonuses): the flags
-- may carry `bonus`, a list of Modifier entries the server derived from the player's pets
-- (Systems/Perks.get). They apply after the registry's entries and before `extra`; without them every
-- stat is unchanged (ARC-01-AC3).

local Modifiers = require(script.Parent.Parent.Config.Modifiers)

local StatLogic = {}

export type Flags = { [string]: any }

-- A modifier applies when its flag is set for the player, or always when its flag is "always".
local function applies(m: Modifiers.Modifier, stat: string, flags: Flags?): boolean
	return m.stat == stat and (m.when == "always" or (flags ~= nil and flags[m.when] == true))
end

-- clamp((base + sum of add) x each mult in list order, floor, cap); `extra` entries apply after the
-- registry's. Multipliers are applied one by one in list order so results match the pre-ARC-01
-- formulas bit for bit.
local NONE: { Modifiers.Modifier } = {}

-- The pet bonus entries in the flags (rev 55), or none.
local function bonusOf(flags: Flags?): { Modifiers.Modifier }
	local list = flags and flags.bonus
	return if type(list) == "table" then list :: any else NONE
end

-- Spec rev 164 (OPS-02): the server-wide live-ops boosts in the flags (Systems/LiveOps through
-- Systems/Perks.get; Logic/LiveOpsLogic.modifiers), or none. They apply after the pet bonuses, inside the
-- stat caps like every other entry.
local function liveOf(flags: Flags?): { Modifiers.Modifier }
	local list = flags and flags.live
	return if type(list) == "table" then list :: any else NONE
end

function StatLogic.compute(stat: Modifiers.Stat, base: number, flags: Flags?, extra: { Modifiers.Modifier }?): number
	local lists = { Modifiers.list, bonusOf(flags), liveOf(flags), extra or NONE }
	local v = base
	for _, list in lists do
		for _, m in list do
			if applies(m, stat, flags) and m.add then
				v += m.add
			end
		end
	end
	for _, list in lists do
		for _, m in list do
			if applies(m, stat, flags) and m.mult then
				v *= m.mult
			end
		end
	end
	local cap = Modifiers.caps[stat]
	if cap then
		v = math.min(v, cap)
	end
	local floor = Modifiers.floors[stat]
	if floor then
		v = math.max(v, floor)
	end
	return v
end

-- The modifier entries that apply to a stat for these flags (for UI breakdowns and tests).
function StatLogic.active(stat: Modifiers.Stat, flags: Flags?): { Modifiers.Modifier }
	local out = {}
	for _, list in { Modifiers.list, bonusOf(flags), liveOf(flags) } do
		for _, m in list do
			if applies(m, stat, flags) then
				table.insert(out, m)
			end
		end
	end
	return out
end

return StatLogic
