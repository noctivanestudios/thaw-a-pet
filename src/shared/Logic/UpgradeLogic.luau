--!strict
-- Pure Coin upgrade rules (GAME_SPEC §4 Upgrades, §3 Heaters and gear, R7, R18; UPG-01). Seven tracks:
-- heater tier 1..12, Beam 0..20, Boots ("Speed") 0..48 (rev 100), Net 0..30, exhibit slots bought 0..6,
-- Bestiary research 0..4 (ALB-01, rev 35: bought here, read by the Bestiary) and follow slots 1..5
-- (FOL-02, rev 60: each slot opened by a zone unlock, §3 Follow slots). Rev 106 (R44, OVH-03): three tool
-- rows, Cooling (`cooling`), Overheat Limit (`capacity`), levels 0..7 priced
-- from EconomyData.tool (Logic/ToolStatsLogic): level n opens when zone n + 1 is unlocked, and the rows
-- are hidden until Amber Quarry is (the meter starts in zone 2).
-- Every purchase is the next level of one track, priced from EconomyData.json through EconomyLogic.
-- `check` decides, `apply` changes the plain profile table, `card` is what the Upgrades panel shows.
-- No Instances, no services: Systems/Upgrades, the client panel and the tests call the same code.

local Shared = script.Parent.Parent
local EconomyData = require(Shared.Config.EconomyData) :: any
local Biomes = require(Shared.Config.Biomes)
local IceClasses = require(Shared.Config.IceClasses)
local UiText = require(Shared.Config.UiText)
local Format = require(Shared.Format)
local EconomyLogic = require(script.Parent.EconomyLogic)
local CatchLogic = require(script.Parent.CatchLogic)
local IceLogic = require(script.Parent.IceLogic)
local HeatLogic = require(script.Parent.HeatLogic)
local IceSpawnLogic = require(script.Parent.IceSpawnLogic)
local ToolStatsLogic = require(script.Parent.ToolStatsLogic)

local UpgradeLogic = {}

export type Kind = "heater" | "beam" | "boots" | "net" | "slot" | "bestiary" | "follow" | "cooling" | "capacity"

export type Track = {
	kind: Kind,
	field: string, -- profile field holding the level
	min: number, -- level of a fresh profile
	max: number,
	sink: string, -- Analytics.SINKS transaction type
}

-- Panel order (GAME_SPEC §8 Upgrades screen; FOL-02: follow slots are the seventh row; rev 106: the
-- two tool rows after them).
local KINDS: { Kind } = { "heater", "beam", "boots", "net", "slot", "bestiary", "follow", "cooling", "capacity" }
UpgradeLogic.KINDS = KINDS

-- The tool rows (rev 106, R44): Coins, sink Tool, gated per level by a zone and hidden before Amber.
local TOOL_ROWS: { [string]: boolean } = { cooling = true, capacity = true }
UpgradeLogic.TOOL_ROWS = TOOL_ROWS

-- Whether `kind` is a tool row.
function UpgradeLogic.isToolRow(kind: any): boolean
	return type(kind) == "string" and TOOL_ROWS[kind] == true
end

UpgradeLogic.TRACKS = {
	heater = { kind = "heater", field = "heater", min = 1, max = EconomyLogic.HEATER_MAX, sink = "Heater" },
	beam = { kind = "beam", field = "beam", min = 0, max = EconomyData.beam.maxLevel, sink = "Beam" },
	boots = { kind = "boots", field = "boots", min = 0, max = EconomyData.boots.maxLevel, sink = "Boots" },
	net = { kind = "net", field = "net", min = 0, max = EconomyData.net.maxLevel, sink = "Net" },
	slot = { kind = "slot", field = "slotsBought", min = 0, max = #EconomyData.slots.prices, sink = "Slot" },
	-- research levels of the Bestiary (EconomyData.bestiary.research: one price per level)
	bestiary = {
		kind = "bestiary",
		field = "bestiaryLevel",
		min = 0,
		max = #EconomyData.bestiary.research,
		sink = "Bestiary",
	},
	-- follow slots owned (rev 60, R40): 1 free, bought one at a time up to EconomyData.follow.max;
	-- sink Slot with sku follow<n> (§12, no new transaction type)
	follow = {
		kind = "follow",
		field = "followSlots",
		min = EconomyData.follow.free,
		max = EconomyData.follow.max,
		sink = "Slot",
	},
	-- tool rows (rev 106, R44): profile fields of the same names, levels 0..EconomyData.tool.max; sink
	-- Tool with sku <row><n> (§12)
	cooling = { kind = "cooling", field = "cooling", min = 0, max = ToolStatsLogic.ROW_MAX, sink = "Tool" },
	capacity = { kind = "capacity", field = "capacity", min = 0, max = ToolStatsLogic.ROW_MAX, sink = "Tool" },
} :: { [string]: Track }

-- The saved level of a track (whole, clamped to the track range; a missing field reads as `min`).
function UpgradeLogic.level(profile: { [string]: any }, kind: Kind): number
	local track = UpgradeLogic.TRACKS[kind]
	local v = profile[track.field]
	if type(v) ~= "number" or v ~= v then
		return track.min
	end
	return math.clamp(math.floor(v), track.min, track.max)
end

-- Coins to go from `level` to `level + 1`, or nil at the track's max.
function UpgradeLogic.price(kind: Kind, level: number): number?
	local track = UpgradeLogic.TRACKS[kind]
	if level >= track.max then
		return nil
	end
	if kind == "heater" then
		return EconomyLogic.nextHeaterCost(level)
	elseif kind == "slot" then
		return EconomyLogic.nextSlotCost(level)
	elseif kind == "bestiary" then
		return EconomyData.bestiary.research[level + 1]
	elseif kind == "follow" then
		return EconomyLogic.followSlotCost(level + 1)
	elseif TOOL_ROWS[kind] then
		return ToolStatsLogic.rowPrice(level + 1)
	end
	return EconomyLogic.gearCost(kind :: any, level)
end

-- The zone whose unlock opens the next level of `kind` (follow slots and the tool rows have one; nil
-- otherwise and at the max).
function UpgradeLogic.gate(kind: Kind, level: number): string?
	if kind == "follow" then
		return EconomyLogic.followSlotZone(level + 1)
	elseif TOOL_ROWS[kind] then
		return ToolStatsLogic.rowZone(level + 1)
	end
	return nil
end

-- Whether the panel hides the row (rev 106: the tool rows until Amber Quarry is unlocked).
function UpgradeLogic.hidden(profile: { [string]: any }, kind: Kind): boolean
	if not TOOL_ROWS[kind] then
		return false
	end
	local zones = profile.zones
	return not (type(zones) == "table" and zones[ToolStatsLogic.ROWS_OPEN] == true)
end

-- Whether the zone gating the next level of `kind` is unlocked in `profile.zones` (true without a gate).
local function gateOpen(profile: { [string]: any }, kind: Kind, level: number): (boolean, string?)
	local zone = UpgradeLogic.gate(kind, level)
	if zone == nil then
		return true, nil
	end
	local zones = profile.zones
	return type(zones) == "table" and zones[zone] == true, zone
end

-- Whether `kind` names a track (the remote sends a string; anything else is refused).
function UpgradeLogic.isKind(kind: any): boolean
	return type(kind) == "string" and #kind <= 16 and UpgradeLogic.TRACKS[kind] ~= nil
end

-- (ok, reason?, price?, nextLevel?) for buying the next level of `kind`. `expected` (optional) is the
-- level the client meant to buy: a stale or skipping request ("next level only") is refused.
-- Reasons: "option" (unknown kind), "stale" (expected level is not the next one), "max level",
-- "zone" (follow slots: the zone that opens the next slot is locked, FOL-02), "not enough coins" (the
-- same text Systems/Wallet returns).
function UpgradeLogic.check(profile: { [string]: any }, kind: any, expected: any?): (boolean, string?, number?, number?)
	if not UpgradeLogic.isKind(kind) then
		return false, "option"
	end
	local level = UpgradeLogic.level(profile, kind)
	local nextLevel = level + 1
	if expected ~= nil then
		if type(expected) ~= "number" or expected ~= nextLevel then
			return false, "stale"
		end
	end
	local price = UpgradeLogic.price(kind, level)
	if price == nil then
		return false, "max level"
	end
	if not gateOpen(profile, kind, level) then
		return false, "zone", nil, nextLevel
	end
	local coins = profile.coins
	if type(coins) ~= "number" or coins ~= coins or coins < price then
		return false, "not enough coins", price, nextLevel
	end
	return true, nil, price, nextLevel
end

-- Moves the track one level up (call only after `check` passed and the Coins were spent).
function UpgradeLogic.apply(profile: { [string]: any }, kind: Kind): number
	local track = UpgradeLogic.TRACKS[kind]
	local nextLevel = math.min(UpgradeLogic.level(profile, kind) + 1, track.max)
	profile[track.field] = nextLevel
	return nextLevel
end

-- Analytics sku of the level bought (heater id, or track name + level / slot number).
function UpgradeLogic.sku(kind: Kind, nextLevel: number): string
	if kind == "heater" then
		return EconomyLogic.heater(nextLevel).id
	elseif kind == "slot" then
		return `slot{EconomyData.slots.free + nextLevel}`
	elseif kind == "bestiary" then
		return `L{nextLevel}`
	end
	return `{kind}{nextLevel}` -- follow slots: follow2..follow5 (§12)
end

-- Number text for the cards: whole numbers keep one decimal ("16.0"), others up to two ("16.45");
-- 1,000 and above use the short suffixes.
function UpgradeLogic.decimal(n: number): string
	if math.abs(n) >= 1000 then
		return Format.short(n)
	end
	local text = string.format("%.2f", n)
	text = string.gsub(text, "0$", "")
	return text
end

-- Block classes a heater upgrade opens (R18) in the zones the player has unlocked, in chain order:
-- `{ { zone = name, class = id } }` for every class whose needed heat is above `fromHeat` and at most
-- `toHeat` (rev 90: the player's Heat before and after, bonus included)
-- and that the zone spawns at all (spec rev 20: Birch has no Titan or Core blocks).
function UpgradeLogic.opens(
	zones: { [string]: boolean }?,
	fromHeat: number,
	toHeat: number
): { { zone: string, class: string } }
	local out = {}
	for _, biome in Biomes.list do
		if zones and zones[biome.id] == true then
			for _, cls in IceClasses.list do
				local need = IceLogic.requiredHeat(biome.id, cls.id)
				if need > fromHeat and need <= toHeat and IceSpawnLogic.cap(biome.id, cls.id) ~= 0 then
					table.insert(out, { zone = biome.name, class = cls.id })
				end
			end
		end
	end
	return out
end

export type Card = {
	kind: Kind,
	title: string,
	level: number,
	max: number,
	line: string, -- "before -> after" (or the final value with "(max)")
	note: string, -- what the next level does ("Maximum level reached" at the max)
	need: string?, -- "Need N more" when the Coins are short
	price: number?,
	maxed: boolean,
	affordable: boolean,
	reason: string?, -- refusal reason code when not buyable now
	locked: boolean, -- the zone that opens the next level is locked: the line names it, no price (FOL-02)
	hidden: boolean, -- the panel does not show the row (rev 106: the tool rows before Amber Quarry)
}

local T = UiText.upgrades

local function noteFor(kind: Kind, _profile: { [string]: any }, level: number): string
	if kind == "heater" then
		-- 2026-12-06 owner: no "Opens <class> ice in <zone> (+N more)" note: a heater is Heat, and Heat
		-- decides which ice opens; the line "Heat a -> b (next heater)" says it all
		return ""
	elseif kind == "beam" then
		return "" -- rev 90: "Thaw Speed" and its line say it all (owner: minimal text)
	elseif kind == "boots" then
		return T.bootsNote
	elseif kind == "net" then
		-- the catch ring speed bonus now and after this level (owner 2026-12-06: "it does not show how the
		-- catch speed changes"); CatchLogic: ring rate x (1 + rateStep x level)
		local step = EconomyData.net.rateStep * 100
		return string.format(T.netNote, math.round(step * level), math.round(step * (level + 1)))
	elseif kind == "bestiary" then
		return T.bestiaryNotes[level + 1] or T.maxNote
	elseif kind == "follow" then
		return T.followNote
	elseif TOOL_ROWS[kind] then
		return "" -- rev 106: the title and its line say it all (owner: minimal text)
	end
	return T.slotNote
end

local function plusPercent(fraction: number): string
	return "+" .. tostring(math.round(fraction * 100)) .. "%"
end

-- Value of a track at a level, as card text. Heater: the player's Heat with that heater (rev 90: heater
-- heat x (1 + the player's bonus), the one meaning of Heat the badges use); Thaw Speed: the thaw time
-- cut, "+4%" a level (the line width 1 / (1 + 0.04 x level), EconomyLogic.lineWidth without passes or
-- pets); Bestiary research: its part of the Heat bonus.
local function value(kind: Kind, level: number, perks: EconomyLogic.Perks?, heatBonus: number): string
	if kind == "heater" then
		return Format.short(HeatLogic.effective(level, heatBonus))
	elseif kind == "beam" then
		return plusPercent(EconomyLogic.beamSpeed(level) - 1)
	elseif kind == "bestiary" then
		return plusPercent(HeatLogic.research(level))
	elseif kind == "boots" then
		return UpgradeLogic.decimal(EconomyLogic.walkSpeed(level, perks))
	elseif kind == "net" then
		return UpgradeLogic.decimal(CatchLogic.netRadius(level))
	elseif kind == "follow" then
		return tostring(level)
	elseif TOOL_ROWS[kind] then
		return plusPercent(ToolStatsLogic.rowShare(kind, level)) -- rev 106: "+0%" -> "+5%" (the row alone)
	end
	return tostring(EconomyLogic.slotCount(level, perks))
end

-- What the Upgrades panel shows for one track (GAME_SPEC §8: before -> after, price, why not).
function UpgradeLogic.card(profile: { [string]: any }, kind: Kind, perks: EconomyLogic.Perks?): Card
	local track = UpgradeLogic.TRACKS[kind]
	local level = UpgradeLogic.level(profile, kind)
	local ok, reason, price = UpgradeLogic.check(profile, kind)
	local maxed = level >= track.max
	local fmt = T.line[kind]
	local bonus = HeatLogic.bonusFromState(profile)
	local line
	if maxed then
		line = string.format(fmt.max, value(kind, level, perks, bonus))
	else
		line = string.format(fmt.next, value(kind, level, perks, bonus), value(kind, level + 1, perks, bonus))
	end
	local title = T.title[kind]
	if kind == "heater" then
		-- the heater card names the heater held now; the line names the next one
		title = string.format(T.heaterTitle, EconomyLogic.heater(level).name)
		if not maxed then
			line ..= string.format(T.heaterNext, EconomyLogic.heater(level + 1).name)
		end
	end
	-- follow slots (FOL-02, §8) and the tool rows (rev 106): before its zone is unlocked the row names
	-- the zone and shows no price
	local locked = not maxed and reason == "zone"
	if locked then
		local zone = UpgradeLogic.gate(kind, level)
		line = string.format(T.opensIn, if zone then Biomes.get(zone).name else "?")
	end
	local note = if maxed then T.maxNote else noteFor(kind, profile, level)
	local need = nil
	if not ok and reason == "not enough coins" and price then
		local coins = if type(profile.coins) == "number" and profile.coins == profile.coins then profile.coins else 0
		need = string.format(T.needMore, Format.coins(math.max(0, price - math.max(coins, 0))))
	end
	return {
		kind = kind,
		title = title,
		level = level,
		max = track.max,
		line = line,
		note = note,
		need = need,
		price = if maxed or locked then nil else price,
		maxed = maxed,
		affordable = ok,
		reason = reason,
		locked = locked,
		hidden = UpgradeLogic.hidden(profile, kind),
	}
end

return UpgradeLogic
