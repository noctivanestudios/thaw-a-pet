--!strict
-- Tool stat sources (GAME_SPEC R44, §3 Overheat and tool power, §4 Upgrades; spec rev 106, rev 109,
-- rev 118; OVH-03). Pure: no Instances, no services. The two Upgrades rows Cooling (`cooling`),
-- Overheat Limit (`capacity`) from EconomyData `tool`, and the combination
-- of a player's sources into the four stats that Systems/Overheat fixes at each attempt's start
-- (Systems/Bonuses.toolStats is the server source behind Systems/Overheat.setStatsSource).
--
-- `fromSources` maps the pets' tool-kind totals (Logic/BonusLogic state.totals: talents on show plus
-- the huddles following, already capped per kind by EconomyData.talents.caps; an offered pet counts for
-- nothing), the saved row levels and the strongest Frost aura near the player onto
-- Logic/OverheatLogic.stats, which applies the pets' caps, adds Frost aura and the rows, then the total
-- caps (one combination rule, kept in OverheatLogic).

local EconomyData = require(script.Parent.Parent.Config.EconomyData) :: any
local OverheatLogic = require(script.Parent.OverheatLogic)

local ToolStatsLogic = {}

local TOOL: any = EconomyData.tool

-- The talent kind (Config/Talents, EconomyData.talents) behind each stat: Overheat Limit is the kind
-- `capacity` (rev 109: the Upgrades id stays `capacity`); the others share their name.
local KIND: { [string]: string } = {
	cooling = "cooling",
	limit = "capacity",
	emergency = "emergency",
	mastery = "mastery",
}
ToolStatsLogic.KIND = KIND

-- The stat each Upgrades row raises.
local ROW_STAT: { [string]: string } = { cooling = "cooling", capacity = "limit" }
ToolStatsLogic.ROW_STAT = ROW_STAT

ToolStatsLogic.ROWS = TOOL.rows :: { string } -- Upgrades ids, panel order
ToolStatsLogic.ROW_MAX = TOOL.max :: number
-- The zone whose unlock shows the rows (Amber Quarry: the meter starts in zone 2).
ToolStatsLogic.ROWS_OPEN = TOOL.opens :: string

-- A row's level as a whole number 0..ROW_MAX (anything else reads 0).
function ToolStatsLogic.rowLevel(level: any): number
	if type(level) ~= "number" or level ~= level then
		return 0
	end
	return math.clamp(math.floor(level), 0, ToolStatsLogic.ROW_MAX)
end

-- The stat share a row gives at `level` (level x its step: Cooling +6 %, Overheat Limit +12 %).
function ToolStatsLogic.rowShare(row: string, level: any): number
	local step = TOOL.steps[row]
	if type(step) ~= "number" then
		return 0
	end
	return ToolStatsLogic.rowLevel(level) * step
end

local function levelIndex(n: any): boolean
	return type(n) == "number" and n == math.floor(n) and n >= 1 and n <= ToolStatsLogic.ROW_MAX
end

-- Coins for level `n` of a row (1..ROW_MAX), else nil. The three rows share one price list.
function ToolStatsLogic.rowPrice(n: number): number?
	return if levelIndex(n) then TOOL.prices[n] else nil
end

-- The zone id whose unlock opens level `n` of every row (level n: zone n + 1), else nil.
function ToolStatsLogic.rowZone(n: number): string?
	return if levelIndex(n) then TOOL.zones[n] else nil
end

-- The six stats of a player from their sources (R44): `totals` the capped pet totals per talent kind,
-- `levels` the saved row levels (profile.cooling / capacity), `aura` the strongest Frost
-- aura Cooling near the player. Each part is checked; a missing or malformed part counts 0.
export type Sources = { totals: { [string]: any }?, levels: { [string]: any }?, aura: number? }
function ToolStatsLogic.fromSources(src: Sources?): OverheatLogic.Stats
	local totals = if src and type(src.totals) == "table" then src.totals else {}
	local levels = if src and type(src.levels) == "table" then src.levels else {}
	local pets: { [string]: number } = {}
	for stat, kind in KIND do
		local v = totals[kind]
		pets[stat] = if type(v) == "number" and v == v then v else 0
	end
	local rows: { [string]: number } = {}
	for _, row in ToolStatsLogic.ROWS do
		rows[ROW_STAT[row]] = ToolStatsLogic.rowShare(row, levels[row])
	end
	local aura = if src and type(src.aura) == "number" then src.aura else nil
	return OverheatLogic.stats({ pets = pets, rows = rows, aura = aura })
end

return ToolStatsLogic
