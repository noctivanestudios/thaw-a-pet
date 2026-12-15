--!strict
-- The texts of pet bonuses (GAME_SPEC §8 "Talents, skills, huddles"; TAL-01-AC5/AC6, SKL-01-AC7,
-- HDL-02). Pure, so tests pin every line's length (at most 40 characters).
-- * Pets detail line: "On show: Thaw speed +8%" (talent) or "Following: Sure-foot, walk +3%" (skill;
--   rev 106: "On show: Recovery 8%", "Following: Frost aura, cooling +4%"),
--   " (max)" while the kind (or the skill) is at its limit. Drawn bright when the server's state is
--   "on" or "max", grey when "off".
-- * Effects: "Catch speed +15%", "Collector +15 min" (the Huddles tab and the card).
-- * Bestiary L4: the kind or skill without a number ("On show: Thaw speed", "Following: Sure-foot").
-- * `talentLine(species, stars)`: the Pets detail line a pet of that species shows (no server state).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Abilities = require(ReplicatedStorage.Shared.Config.Abilities)
local PetsConfig = require(ReplicatedStorage.Shared.Config.Pets)
local Talents = require(ReplicatedStorage.Shared.Config.Talents)
local UiText = require(ReplicatedStorage.Shared.Config.UiText)
local BonusLogic = require(ReplicatedStorage.Shared.Logic.BonusLogic)

local T = UiText.petMeta

local BonusText = {}

BonusText.MAX_LENGTH = 40

local function finite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

-- "8", "4.5", "12": one decimal at most, no trailing zero.
function BonusText.number(n: number): string
	if not finite(n) then
		return "0"
	end
	local text = string.format("%.1f", math.floor(n * 10 + 0.5) / 10)
	text = string.gsub(text, "%.0$", "")
	return text
end

-- "+8%" from 0.08; "-15%" from -0.15.
function BonusText.percent(fraction: number): string
	local v = if finite(fraction) then fraction * 100 else 0
	return (if v < 0 then "-" else "+") .. BonusText.number(math.abs(v)) .. "%"
end

-- A talent kind's effect: "Thaw speed +8%", "Collector +10 min"; rev 106 tool kinds "Cooling +5%",
-- "Overheat limit +16%" and, for a share (Recovery, Emergency cooling, Overdrive mastery), no sign:
-- "Recovery 8%".
function BonusText.effect(kind: string, value: number): string
	local name = T.kind[kind] or kind
	if kind == "collector" then
		return `{name} {string.format(T.minutes, BonusText.number(value))}`
	end
	if T.plain[kind] then
		return `{name} {BonusText.number(if finite(value) then value * 100 else 0)}%`
	end
	return `{name} {BonusText.percent(value)}`
end

-- A skill's text: "Sure-foot, walk +3%", "Magnet, every 12 min", "Keen nose, 100 studs".
function BonusText.skill(id: string, value: number): string
	local fmt = T.skill[id]
	if not fmt then
		return id
	end
	if id == "magnet" or id == "keenNose" then
		return string.format(fmt, BonusText.number(value))
	elseif id == "steady" then
		return string.format(fmt, BonusText.percent(-value))
	end
	return string.format(fmt, BonusText.percent(value))
end

local function isSkill(k: string): boolean
	local a = Abilities.byId[k]
	return a ~= nil and a.kind == "pet"
end

-- The Pets detail line of a server line (BonusLogic.Line: k, v, st).
function BonusText.line(line: { k: string, v: number, st: string }): string
	local body = if isSkill(line.k)
		then string.format(T.following, BonusText.skill(line.k, line.v))
		else string.format(T.onShow, BonusText.effect(line.k, line.v))
	if line.st == "max" then
		body ..= T.max
	end
	return body
end

-- Whether a line counts now (bright) or not (grey).
function BonusText.counts(line: { st: string }): boolean
	return line.st == "on" or line.st == "max"
end

-- The line a species' pet with `stars` shows (no server state), or nil.
function BonusText.talentLine(speciesId: string, stars: number): string?
	local sp = PetsConfig.byId[speciesId]
	if not sp then
		return nil
	end
	local kind = Talents.kindOf(speciesId)
	if kind then
		return BonusText.line({ k = kind, v = BonusLogic.talentValue(kind, sp.rarity, stars), st = "on" })
	end
	local ability = Abilities.pet[speciesId]
	if ability then
		local v = BonusLogic.skillLine(ability.id, BonusLogic.units(sp.rarity))
		return BonusText.line({ k = ability.id, v = v, st = "on" })
	end
	return nil
end

-- The Bestiary L4 line: the kind or skill without a number, or nil (Common to Rare).
function BonusText.bestiary(speciesId: string): string?
	local kind = Talents.kindOf(speciesId)
	if kind then
		return string.format(T.onShow, T.kind[kind] or kind)
	end
	local ability = Abilities.pet[speciesId]
	if ability then
		return string.format(T.following, ability.name)
	end
	return nil
end

return BonusText
