--!strict
-- Unlock conditions (GAME_SPEC §4 Extension seams, ARC-01): one shape for every "is this open to the
-- player" check (zones today; abilities, ice classes, titles and biome mechanics later). Pure: it
-- reads a profile-like table, never changes it, and says why a check fails.
--
-- Adding a condition kind: add it to Condition and a branch in `check`, with its reason text.

export type Condition =
	{ kind: "coins", amount: number }
	| { kind: "zone", id: string }
	| { kind: "heat", level: number }
	| { kind: "stat", stat: string, min: number }
	| { kind: "species", zone: string, count: number } -- spec rev 150 (R13): species of a zone found
	| { kind: "all", of: { Condition } }

export type ProfileLike = {
	coins: number?,
	zones: { [string]: boolean }?,
	heater: number?,
	stats: { [string]: number }?,
	-- spec rev 150: species found per zone id (Logic/ZoneGateLogic counts them from the album; this module
	-- stays catalogue-free)
	speciesFound: { [string]: number }?,
}

local UnlockLogic = {}

-- true when the profile meets the condition; otherwise false and a reason for the player.
function UnlockLogic.check(cond: Condition, profile: ProfileLike): (boolean, string?)
	if cond.kind == "coins" then
		local c = cond :: { kind: "coins", amount: number }
		local have = profile.coins or 0
		if have >= c.amount then
			return true, nil
		end
		return false, `needs {c.amount} Coins`
	elseif cond.kind == "zone" then
		local c = cond :: { kind: "zone", id: string }
		if profile.zones and profile.zones[c.id] == true then
			return true, nil
		end
		return false, `needs zone {c.id}`
	elseif cond.kind == "heat" then
		local c = cond :: { kind: "heat", level: number }
		if (profile.heater or 0) >= c.level then
			return true, nil
		end
		return false, `needs heater level {c.level}`
	elseif cond.kind == "stat" then
		local c = cond :: { kind: "stat", stat: string, min: number }
		local v = if profile.stats then profile.stats[c.stat] else nil
		if (v or 0) >= c.min then
			return true, nil
		end
		return false, `needs {c.stat} {c.min}`
	elseif cond.kind == "species" then
		local c = cond :: { kind: "species", zone: string, count: number }
		local found = if profile.speciesFound then profile.speciesFound[c.zone] else nil
		if (found or 0) >= c.count then
			return true, nil
		end
		return false, `needs {c.count} {c.zone} species`
	elseif cond.kind == "all" then
		local c = cond :: { kind: "all", of: { Condition } }
		for _, sub in c.of do
			local ok, reason = UnlockLogic.check(sub, profile)
			if not ok then
				return false, reason
			end
		end
		return true, nil
	end
	return false, "unknown condition"
end

return UnlockLogic
