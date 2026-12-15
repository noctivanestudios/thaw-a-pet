--!strict
-- Pet bonuses (GAME_SPEC R36 talents, R37 huddles, R38 follower skills; §3 Talents, §3 Follower
-- skills, §3 Huddles, §4 Bonuses; TAL-01, SKL-01, HDL-01). Pure: everything is derived from a saved
-- profile, so tests pin it with fixture profiles and the server (Systems/Bonuses) recomputes it.
--
-- * Talents (R36): an Epic-or-rarer species with a talent (Config/Talents) gives its kind's step x
--   rarity units x (1 + starStep x (stars - 1)) while a pet of it stands on an active exhibit slot. One
--   copy per species counts: the most stars, then the highest income (then the uid, so every server
--   picks the same one).
-- * Huddles (R37): a follow huddle is active while one pet of every member species follows; a base
--   huddle (spec rev 129) while one pet of every member species is on show on an active exhibit slot;
--   worth (perMember x members + base + rareBonus x Legendary-or-rarer members) x the kind's step. The
--   catalogue is server-only (ServerScriptService PetMeta/Huddles) and comes in through
--   `config.huddles`. Show best keeps the counting members of active base huddles on show (`baseKeep`).
-- * Per kind, counting talents and active huddles add up, then the kind's cap applies.
-- * Skills (R38): a follower of a skill species (Config/Abilities kind "pet") has strength s = rarity
--   units at every evolution (rev 182). The same skill from two followers does not stack: the highest s
--   counts, on a tie the one that has followed longest.
-- * Pets offered in the open trade count for nothing (R36: "until the trade commits").
--
-- `modifiers` turns a state into Config/Modifiers entries (Systems/Perks.get `bonus`; Logic/StatLogic
-- applies them). Thaw talents, thaw huddles and Hearth narrow the thaw lines through the rev 69 stat
-- "lineWidth" (P0's Config/Modifiers and EconomyLogic.lineWidth, GAME_SPEC §3): 1 / (1 + bonus).
-- WIDTH_ON switches those entries off for a test or a rollback.
-- Heat talents and Heat huddles (spec rev 90) give no modifier: their capped total (`totals.heat`) joins
-- Bestiary research in the player's Heat (Logic/HeatLogic, Systems/Heat; R18).
-- The six tool kinds (rev 106, R44: Config/Talents.TOOL) and Frost aura give no modifier either: their
-- totals and the strongest Frost aura near a player go to Logic/ToolStatsLogic.fromSources at each thaw
-- attempt's start (Systems/Bonuses.toolStats, Systems/Overheat).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Abilities = require(ReplicatedStorage.Shared.Config.Abilities)
local EconomyData = require(ReplicatedStorage.Shared.Config.EconomyData) :: any
local PetTypes = require(ReplicatedStorage.Shared.Config.PetTypes)
local PetsConfig = require(ReplicatedStorage.Shared.Config.Pets)
local Rarities = require(ReplicatedStorage.Shared.Config.Rarities)
local Talents = require(ReplicatedStorage.Shared.Config.Talents)
local EconomyLogic = require(ReplicatedStorage.Shared.Logic.EconomyLogic)
local ExhibitLogic = require(ReplicatedStorage.Shared.Logic.ExhibitLogic)

local BonusLogic = {}

-- Rev 69 line width (P0's stat, on main since the rev 69 merge). P0's `kit.*` lineWidth entries in
-- Config/Modifiers wait on flags ("huddle:*", "skill:*") that only tools/sim/trace_sim.luau sets, so
-- they never stack with these.
BonusLogic.WIDTH_STAT = "lineWidth"
BonusLogic.WIDTH_ON = true

export type Kind = Talents.Kind
export type LineState = "on" | "off" | "max"

-- A huddle definition (server-only catalogue, PetMeta/Huddles). `place` (spec rev 129): "follow" (the
-- default when missing, rev 60) or "base".
export type HuddleDef = { id: string, name: string, kind: string, place: string?, members: { string } }
export type Place = "follow" | "base"

export type Config = {
	huddles: { HuddleDef }, -- the catalogue (empty on clients: they never have it)
	active: number, -- active exhibit slots (EconomyLogic.slotCount)
	offered: { [string]: boolean }?, -- pets offered in the open trade
}

export type Talent = { uid: string, sp: string, kind: string, value: number }
export type Huddle = { id: string, kind: string, place: Place, value: number }
export type Skill = { id: string, uid: string, sp: string, s: number }
-- One line per Epic-or-rarer pet (PetsSync `bonus`): `k` the talent kind or the skill id, `v` the value
-- the line shows (Logic/BonusText), `st` on, off or max.
export type Line = { k: string, v: number, st: LineState }

export type State = {
	talents: { [string]: Talent }, -- species id -> its counting copy
	huddles: { Huddle }, -- the active huddles, catalogue order
	sums: { [string]: number }, -- per kind, before the cap
	totals: { [string]: number }, -- per kind, capped
	skills: { [string]: Skill }, -- skill id -> the follower that applies it
	lines: { [string]: Line }, -- pet uid -> its line
}

local function finite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

local function stars(rec: any): number
	local n = rec and rec.stars
	return if finite(n) and n >= 1 then math.floor(n) else 1
end

local function rarityOf(sp: string): string?
	local def = PetsConfig.byId[sp]
	return def and def.rarity
end

-- Rarity units: Epic 1 ... Divine 6; 0 below Epic (no talent, no skill).
function BonusLogic.units(rarity: string?): number
	local u = rarity and EconomyData.talents.units[rarity]
	return if finite(u) then u else 0
end

-- Exhibit talent strength: units x (1 + starStep x (stars - 1)).
function BonusLogic.strength(rarity: string?, starCount: number): number
	local s = if finite(starCount) and starCount >= 1 then math.floor(starCount) else 1
	return BonusLogic.units(rarity) * (1 + EconomyData.talents.starStep * (s - 1))
end

function BonusLogic.step(kind: string): number
	local v = EconomyData.talents.steps[kind]
	return if finite(v) then v else 0
end

function BonusLogic.cap(kind: string): number
	local v = EconomyData.talents.caps[kind]
	return if finite(v) then v else 0
end

-- A talent's value for a species' rarity and stars (fraction, or minutes for collector).
function BonusLogic.talentValue(kind: string, rarity: string?, starCount: number): number
	return BonusLogic.step(kind) * BonusLogic.strength(rarity, starCount)
end

-- The talent value of one pet record (0 when its species has none).
function BonusLogic.talentOf(rec: any): number
	local kind = rec and Talents.kindOf(rec.sp)
	if not kind then
		return 0
	end
	return BonusLogic.talentValue(kind, rarityOf(rec.sp), stars(rec))
end

-- Huddle units: perMember x members + base + rareBonus x members of rareFrom or rarer.
function BonusLogic.huddleUnits(def: HuddleDef): number
	local h = EconomyData.huddles
	local from = Rarities.byId[h.rareFrom]
	local rare = 0
	for _, sp in def.members do
		if PetTypes.has(sp, "Fairy") then
			return h.fairyUnits
		end
		local r = Rarities.byId[rarityOf(sp) or ""]
		if r and from and r.tier >= from.tier then
			rare += 1
		end
	end
	return h.perMember * #def.members + h.base + h.rareBonus * rare
end

function BonusLogic.huddleValue(def: HuddleDef): number
	return BonusLogic.huddleUnits(def) * BonusLogic.step(def.kind)
end

-- Skills ------------------------------------------------------------------------------------------

-- What a skill of strength `s` does (EconomyData.skills, §3 Follower skills):
-- magnet: interval in minutes (12 / s, at least 3); sureFoot: walk fraction (<= 12 %) and the slick
-- ice velocity change limit; wideNet: radius fraction (<= 25 %); hearth: thaw fraction (<= 15 %);
-- keenNose: radius in studs (<= 200); steady: drain multiplier (>= 0.5) and grace seconds (<= 3).
export type SkillValues = {
	minutes: number?,
	walk: number?,
	accel: number?,
	radius: number?,
	thaw: number?,
	studs: number?,
	drain: number?,
	grace: number?,
	cooling: number?, -- frostAura (rev 106, R44): the overheat Cooling share (<= overheat.auraCap)
}

function BonusLogic.skillValues(id: string, s: number): SkillValues
	local k = EconomyData.skills[id]
	if not k or not finite(s) or s <= 0 then
		return {}
	end
	if id == "magnet" then
		return { minutes = math.max(k.minMinutes, k.minutes / s) }
	elseif id == "sureFoot" then
		return { walk = math.min(k.walkCap, k.walkStep * s), accel = k.slickAccel }
	elseif id == "wideNet" then
		return { radius = math.min(k.radiusCap, k.radiusStep * s) }
	elseif id == "hearth" then
		return { thaw = math.min(k.thawCap, k.thawStep * s) }
	elseif id == "keenNose" then
		return { studs = math.min(k.cap, k.base + k.step * s) }
	elseif id == "steady" then
		return {
			drain = math.max(k.drainFloor, 1 - k.drainStep * s),
			grace = math.min(k.graceCap, k.graceBase + k.graceStep * s),
		}
	elseif id == "frostAura" then
		-- rev 106 (R38, R44): Cooling +4 % x s, at most the overheat section's auraCap (one source)
		return { cooling = math.min(EconomyData.overheat.auraCap, k.coolStep * s) }
	end
	return {}
end

-- The number a skill's line shows, and whether the skill is at its limit.
function BonusLogic.skillLine(id: string, s: number): (number, boolean)
	local v = BonusLogic.skillValues(id, s)
	local k = EconomyData.skills[id] or {}
	if id == "magnet" then
		local m = v.minutes or 0
		return m, m <= (k.minMinutes or 0)
	elseif id == "sureFoot" then
		local w = v.walk or 0
		return w, w >= (k.walkCap or math.huge)
	elseif id == "wideNet" then
		local r = v.radius or 0
		return r, r >= (k.radiusCap or math.huge)
	elseif id == "hearth" then
		local t = v.thaw or 0
		return t, t >= (k.thawCap or math.huge)
	elseif id == "keenNose" then
		local st = v.studs or 0
		return st, st >= (k.cap or math.huge)
	elseif id == "steady" then
		local d = v.drain or 1
		return 1 - d, d <= (k.drainFloor or 0) and (v.grace or 0) >= (k.graceCap or math.huge)
	elseif id == "frostAura" then
		local c = v.cooling or 0
		return c, c >= EconomyData.overheat.auraCap
	end
	return 0, false
end

-- Compute -----------------------------------------------------------------------------------------

local function incomeOf(rec: any): number
	local sp = PetsConfig.byId[rec.sp]
	return if sp then EconomyLogic.petIncome(rec, sp) else 0
end

-- Whether copy `a` beats copy `b` for counting (most stars, then income, then the smaller uid).
local function better(aId: string, a: any, bId: string, b: any): boolean
	local sa, sb = stars(a), stars(b)
	if sa ~= sb then
		return sa > sb
	end
	local ia, ib = incomeOf(a), incomeOf(b)
	if ia ~= ib then
		return ia > ib
	end
	return aId < bId
end
BonusLogic.better = better

-- The counting talent copies among the pets on active slots (offered pets skipped).
local function countingTalents(
	exhibit: { [string]: string },
	pets: { [string]: any },
	active: number,
	offered: { [string]: boolean }?
): { [string]: Talent }
	local best: { [string]: string } = {}
	for key, uid in exhibit do
		local slot = ExhibitLogic.slotFromKey(key)
		local rec = pets[uid]
		if slot and slot <= active and type(rec) == "table" and not (offered and offered[uid]) then
			if Talents.kindOf(rec.sp) then
				local cur = best[rec.sp]
				if cur == nil or better(uid, rec, cur, pets[cur]) then
					best[rec.sp] = uid
				end
			end
		end
	end
	local out: { [string]: Talent } = {}
	for sp, uid in best do
		local kind: string = Talents.kindOf(sp) or ""
		local t: Talent = { uid = uid, sp = sp, kind = kind, value = BonusLogic.talentOf(pets[uid]) }
		out[sp] = t
	end
	return out
end

-- The place a huddle acts from (spec rev 129): "base", else "follow" (rev 60's rule, the default).
function BonusLogic.placeOf(def: HuddleDef): Place
	return if def.place == "base" then "base" else "follow"
end

-- The species in each place (spec rev 129): `follow` the followers' species, `base` the species with a
-- pet on an active exhibit slot (slot <= `active`; every slot when `active` is nil). Pets offered in the
-- open trade count in neither (R36).
export type PlaceSets = { follow: { [string]: boolean }, base: { [string]: boolean } }

function BonusLogic.placeSets(profile: any, offered: { [string]: boolean }?, active: number?): PlaceSets
	local pets = if type(profile.pets) == "table" then profile.pets else {}
	local follow: { [string]: boolean } = {}
	for _, uid in (if type(profile.followers) == "table" then profile.followers else {}) :: { string } do
		local rec = pets[uid]
		if type(rec) == "table" and not (offered and offered[uid]) then
			follow[rec.sp] = true
		end
	end
	local base: { [string]: boolean } = {}
	local limit = if finite(active) then active :: number else math.huge
	for key, uid in (if type(profile.exhibit) == "table" then profile.exhibit else {}) :: { [string]: string } do
		local slot = ExhibitLogic.slotFromKey(key)
		local rec = pets[uid]
		if slot and slot <= limit and type(rec) == "table" and not (offered and offered[uid]) then
			base[rec.sp] = true
		end
	end
	return { follow = follow, base = base }
end

-- Whether every member species of `def` is in `species`.
function BonusLogic.huddleActive(def: HuddleDef, species: { [string]: boolean }): boolean
	for _, sp in def.members do
		if not species[sp] then
			return false
		end
	end
	return true
end

-- The active huddles of a profile (catalogue order): each by its own place (`placeSets`; `active`: the
-- active exhibit slots, every slot when nil). `place` keeps only the huddles of that place.
function BonusLogic.activeHuddles(
	profile: any,
	list: { HuddleDef },
	offered: { [string]: boolean }?,
	active: number?,
	place: Place?
): { HuddleDef }
	local sets = BonusLogic.placeSets(profile, offered, active)
	local out: { HuddleDef } = {}
	for _, def in list do
		local p = BonusLogic.placeOf(def)
		if (place == nil or place == p) and BonusLogic.huddleActive(def, sets[p]) then
			table.insert(out, def)
		end
	end
	return out
end

-- The pets that keep the active base huddles active (spec rev 129; Show best keeps them, Put on base
-- never replaces them): per member species of each active base huddle, its counting copy on an active
-- slot (the highest income, then the smaller uid). Offered pets never count.
function BonusLogic.baseKeep(
	profile: any,
	list: { HuddleDef },
	active: number,
	offered: { [string]: boolean }?
): { [string]: boolean }
	local keep: { [string]: boolean } = {}
	local pets = if type(profile.pets) == "table" then profile.pets else {}
	local need: { [string]: boolean } = {}
	for _, def in BonusLogic.activeHuddles(profile, list, offered, active, "base") do
		for _, sp in def.members do
			need[sp] = true
		end
	end
	if next(need) == nil then
		return keep
	end
	local best: { [string]: string } = {}
	for key, uid in (if type(profile.exhibit) == "table" then profile.exhibit else {}) :: { [string]: string } do
		local slot = ExhibitLogic.slotFromKey(key)
		local rec = pets[uid]
		if slot and slot <= active and type(rec) == "table" and need[rec.sp] and not (offered and offered[uid]) then
			local cur = best[rec.sp]
			if cur == nil then
				best[rec.sp] = uid
			else
				local a, b = incomeOf(rec), incomeOf(pets[cur])
				if a > b or (a == b and uid < cur) then
					best[rec.sp] = uid
				end
			end
		end
	end
	for _, uid in best do
		keep[uid] = true
	end
	return keep
end

-- The counting talent copies of a profile's exhibit (Put on base never replaces them).
function BonusLogic.countingTalents(profile: any, active: number, offered: { [string]: boolean }?): { [string]: Talent }
	local pets = if type(profile.pets) == "table" then profile.pets else {}
	local exhibit = if type(profile.exhibit) == "table" then profile.exhibit else {}
	return countingTalents(exhibit, pets, active, offered)
end

-- The full bonus state of a profile.
function BonusLogic.compute(profile: any, config: Config): State
	local pets = if type(profile.pets) == "table" then profile.pets else {}
	local exhibit = if type(profile.exhibit) == "table" then profile.exhibit else {}
	local offered = config.offered
	local talents = countingTalents(exhibit, pets, config.active, offered)
	local huddles: { Huddle } = {}
	for _, def in BonusLogic.activeHuddles(profile, config.huddles, offered, config.active) do
		local h: Huddle = {
			id = def.id,
			kind = def.kind :: string,
			place = BonusLogic.placeOf(def),
			value = BonusLogic.huddleValue(def),
		}
		table.insert(huddles, h)
	end
	local sums: { [string]: number } = {}
	for _, kind in Talents.KINDS do
		sums[kind] = 0
	end
	for _, t in talents do
		sums[t.kind] += t.value
	end
	for _, h in huddles do
		sums[h.kind] += h.value
	end
	local totals: { [string]: number } = {}
	for kind, v in sums do
		totals[kind] = math.min(v, BonusLogic.cap(kind))
	end
	-- skills: the strongest follower per skill; on a tie the earlier follower (followed longest)
	local skills: { [string]: Skill } = {}
	for _, uid in (if type(profile.followers) == "table" then profile.followers else {}) :: { string } do
		local rec = pets[uid]
		local ability = if type(rec) == "table" then Abilities.pet[rec.sp] else nil
		if ability and not (offered and offered[uid]) then
			local s = BonusLogic.units(rarityOf(rec.sp))
			local cur = skills[ability.id]
			if s > 0 and (cur == nil or s > cur.s) then
				skills[ability.id] = { id = ability.id, uid = uid, sp = rec.sp, s = s }
			end
		end
	end
	-- one line per Epic-or-rarer pet with a talent or a skill
	local lines: { [string]: Line } = {}
	for uid, rec in pets do
		if type(rec) ~= "table" then
			continue
		end
		local kind = Talents.kindOf(rec.sp)
		local ability = Abilities.pet[rec.sp]
		if kind then
			local t = talents[rec.sp]
			local on = t ~= nil and t.uid == uid
			local st: LineState = if not on then "off" elseif sums[kind] >= BonusLogic.cap(kind) then "max" else "on"
			lines[uid] = { k = kind, v = BonusLogic.talentOf(rec), st = st }
		elseif ability then
			local s = BonusLogic.units(rarityOf(rec.sp))
			if s > 0 then
				local v, atMax = BonusLogic.skillLine(ability.id, s)
				local applied = skills[ability.id]
				local on = applied ~= nil and applied.uid == uid
				lines[uid] = { k = ability.id, v = v, st = if not on then "off" elseif atMax then "max" else "on" }
			end
		end
	end
	return { talents = talents, huddles = huddles, sums = sums, totals = totals, skills = skills, lines = lines }
end

-- The Hearth strength value (thaw fraction) a state's owner gives, or 0.
function BonusLogic.hearthOf(state: State?): number
	local h = state and state.skills.hearth
	if not h then
		return 0
	end
	return BonusLogic.skillValues("hearth", h.s).thaw or 0
end

export type HearthOwner = { pos: Vector3, thaw: number }

-- A group gets one Hearth at each validated position, including its own.
function BonusLogic.hearthNear(owners: { HearthOwner }, pos: Vector3?, radius: number): number
	if not pos then
		return 0
	end
	local best = 0
	for _, owner in owners do
		if owner.thaw > best and (owner.pos - pos).Magnitude <= radius then
			best = owner.thaw
		end
	end
	return best
end

-- The Frost aura Cooling a state's owner gives (rev 106, R38, R44), or 0.
function BonusLogic.frostOf(state: State?): number
	local f = state and state.skills.frostAura
	if not f then
		return 0
	end
	return BonusLogic.skillValues("frostAura", f.s).cooling or 0
end

-- The strongest Frost aura near a player (R38: only the strongest; their own included): `owners` are the
-- Frost aura owners' positions and Cooling, `pos` the player's validated position, `radius` the reach.
-- At most one distance check per owner (§13: at most 16 per attempt start).
export type FrostOwner = { pos: Vector3, cooling: number }
function BonusLogic.frostNear(owners: { FrostOwner }, pos: Vector3?, radius: number): number
	if not pos then
		return 0
	end
	local best = 0
	for _, o in owners do
		if o.cooling > best and (o.pos - pos).Magnitude <= radius then
			best = o.cooling
		end
	end
	return best
end

-- Config/Modifiers entries for a state. `hearth`: the strongest Hearth thaw fraction near the player
-- (their own included; Systems/Bonuses measures it), or nil.
function BonusLogic.modifiers(state: State?, hearth: number?): { any }
	local out: { any } = {}
	if not state then
		return out
	end
	local function add(id: string, stat: string, mult: number?, plus: number?)
		table.insert(out, { id = id, stat = stat, source = "pet", when = "always", mult = mult, add = plus })
	end
	local t = state.totals
	if (t.income or 0) > 0 then
		add("pet.income", "incomeBoost", 1 + t.income, nil) -- after the x6 cap (EconomyLogic.incomeMult)
	end
	if (t.coins or 0) > 0 then
		add("pet.coins", "catchCoins", 1 + t.coins, nil)
	end
	if (t.catch or 0) > 0 then
		add("pet.catch", "ringRate", 1 + t.catch, nil)
	end
	if (t.collector or 0) > 0 then
		add("pet.collector", "collectorSeconds", nil, t.collector * 60)
	end
	if BonusLogic.WIDTH_ON and (t.thaw or 0) > 0 then
		add("pet.thaw", BonusLogic.WIDTH_STAT, 1 / (1 + t.thaw), nil)
	end
	if BonusLogic.WIDTH_ON and hearth and hearth > 0 then
		add("pet.hearth", BonusLogic.WIDTH_STAT, 1 / (1 + hearth), nil)
	end
	local skills = state.skills
	if skills.sureFoot then
		local v = BonusLogic.skillValues("sureFoot", skills.sureFoot.s)
		add("pet.sureFoot", "walkSpeed", 1 + (v.walk or 0), nil)
	end
	if skills.wideNet then
		local v = BonusLogic.skillValues("wideNet", skills.wideNet.s)
		add("pet.wideNet", "netRadius", 1 + (v.radius or 0), nil)
	end
	if skills.steady then
		local v = BonusLogic.skillValues("steady", skills.steady.s)
		local k = EconomyData.skills.steady
		add("pet.steady.drain", "ringDrain", v.drain, nil)
		add("pet.steady.grace", "ringGrace", nil, (v.grace or k.graceBase) - k.graceBase)
	end
	return out
end

-- A short, stable text of what a state changes (Systems/Bonuses resyncs only when it differs).
function BonusLogic.signature(mods: { any }): string
	local parts = {}
	for _, m in mods do
		table.insert(parts, `{m.id}={m.mult or ""}+{m.add or ""}`)
	end
	table.sort(parts)
	return table.concat(parts, ";")
end

-- Show best (R36 steps 1-4, rev 60) --------------------------------------------------------------

type Pick = { id: string, rec: any }

-- The best copy of `sp` among the pets `free` allows (most stars, then income).
local function bestCopy(pets: { [string]: any }, sp: string, free: (string) -> boolean): string?
	local best: string? = nil
	for uid, rec in pets do
		if type(rec) == "table" and rec.sp == sp and free(uid) then
			if best == nil or better(uid, rec, best, pets[best]) then
				best = uid
			end
		end
	end
	return best
end

-- Steady income of an arrangement (relative: the multipliers shared by every arrangement left out):
-- the income on active slots x (1 + min(cap, huddle income + counting Income talents)).
function BonusLogic.steadyIncome(
	exhibit: { [string]: string },
	pets: { [string]: any },
	active: number,
	huddleIncome: number,
	offered: { [string]: boolean }?
): number
	local total = 0
	for key, uid in exhibit do
		local slot = ExhibitLogic.slotFromKey(key)
		local rec = pets[uid]
		if slot and slot <= active and type(rec) == "table" then
			total += incomeOf(rec)
		end
	end
	local sum = huddleIncome
	for _, t in countingTalents(exhibit, pets, active, offered) do
		if t.kind == "income" then
			sum += t.value
		end
	end
	return total * (1 + math.min(sum, BonusLogic.cap("income")))
end

-- Show best (`ExhibitAuto`). `skip`: pets never taken (followers, offered pets); `locked`: pets that
-- keep the slot they hold (offered in the open trade; Codex audit A8). `huddleIncome`: the Income
-- fraction from the active huddles (follow huddles follow, and base huddles stay active through `keep`,
-- so Show best never changes it). `keep` (spec rev 129, `baseKeep`): pets on active slots that stay
-- where they are because an active base huddle counts them.
--   1. Every pet on show whose talent counts stays; so does every pet in `keep`.
--   2. A kept talent pet is swapped for a stored copy of its species with more stars.
--   3. The remaining slots fill by income (ExhibitLogic.best with the kept pets in place).
--   4. Income-talent species not counting, largest talent first: the best stored copy replaces the
--      lowest-income pet on show that is not kept, only while steady income rises; the first swap that
--      does not raise it stops the step.
-- (The spec lists the income fill last; filling first and then trying the Income swaps against the
-- weakest earner gives the same arrangement and lets every swap be judged on the final exhibit.)
-- Thaw, Catch, Coins and Collector talents are never added for their talent (the player uses Base).
function BonusLogic.showBest(
	exhibit: { [string]: string },
	pets: { [string]: any },
	active: number,
	skip: ((string) -> boolean)?,
	locked: ((string) -> boolean)?,
	huddleIncome: number,
	keep: { [string]: boolean }?
): ({ [string]: string }, boolean)
	local offered: { [string]: boolean } = {}
	if locked then
		for uid in pets do
			if locked(uid) then
				offered[uid] = true
			end
		end
	end
	-- 1 and 2: the kept talent pets, upgraded to the stored copy with more stars; the members of active
	-- base huddles stay as they are (rev 129)
	local kept: { [string]: boolean } = {}
	local pinned: { [string]: string } = {} -- slot key -> uid (kept and locked pets)
	for key, uid in exhibit do
		local slot = ExhibitLogic.slotFromKey(key)
		if slot and pets[uid] ~= nil then
			local held = locked ~= nil and locked(uid)
			local member = keep ~= nil and keep[uid] == true and slot <= active and not kept[uid]
			if held or member then
				pinned[key] = uid
				kept[uid] = true
			end
		end
	end
	local onActive: { [string]: boolean } = {}
	for key, uid in exhibit do
		local slot = ExhibitLogic.slotFromKey(key)
		if slot and slot <= active and pets[uid] ~= nil then
			onActive[uid] = true
		end
	end
	local function free(uid: string): boolean
		return not onActive[uid] and not kept[uid] and not (skip and skip(uid)) and not (locked and locked(uid))
	end
	local counting = countingTalents(exhibit, pets, active, offered)
	for _, t in counting do
		if kept[t.uid] then
			continue
		end
		local key = ExhibitLogic.slotOf(exhibit, t.uid)
		if not key then
			continue
		end
		local chosen = t.uid
		local alt = bestCopy(pets, t.sp, free)
		if alt and stars(pets[alt]) > stars(pets[t.uid]) then
			chosen = alt
		end
		pinned[tostring(key)] = chosen
		kept[chosen] = true
	end
	-- 3: the rest by income, around the pinned pets (they act as locked)
	local base: { [string]: string } = {}
	for key, uid in exhibit do
		-- a pinned pet appears once, at its pinned slot (an upgraded copy may sit on an inactive slot)
		if pinned[key] == nil and not kept[uid] then
			base[key] = uid
		end
	end
	for key, uid in pinned do
		base[key] = uid
	end
	local function holds(uid: string): boolean
		return kept[uid] == true
	end
	local function skipAll(uid: string): boolean
		-- a copy replaced by its starrier twin is free to compete by income like any stored pet
		return (skip ~= nil and skip(uid))
	end
	local out = ExhibitLogic.best(base, pets, active, incomeOf, skipAll, holds)
	-- 4: Income talent swaps
	local inOut: { [string]: boolean } = {}
	for _, uid in out do
		inOut[uid] = true
	end
	local now = countingTalents(out, pets, active, offered)
	local tries: { Pick } = {}
	for sp, kind in Talents.BY_SPECIES do
		if kind == "income" and now[sp] == nil then
			local uid = bestCopy(pets, sp, function(id: string): boolean
				return not inOut[id] and not (skip and skip(id)) and not (locked and locked(id))
			end)
			if uid then
				table.insert(tries, { id = uid, rec = pets[uid] })
			end
		end
	end
	table.sort(tries, function(a, b)
		local va, vb = BonusLogic.talentOf(a.rec), BonusLogic.talentOf(b.rec)
		if va ~= vb then
			return va > vb
		end
		return a.id < b.id
	end)
	for _, pick in tries do
		local weakest: string? = nil
		local weakestIncome, weakestSlot = math.huge, 0
		for key, uid in out do
			local slot = ExhibitLogic.slotFromKey(key)
			if slot and slot <= active and not kept[uid] then
				local v = incomeOf(pets[uid])
				if v < weakestIncome or (v == weakestIncome and slot > weakestSlot) then
					weakest, weakestIncome, weakestSlot = key, v, slot
				end
			end
		end
		if not weakest then
			break
		end
		local before = BonusLogic.steadyIncome(out, pets, active, huddleIncome, offered)
		local trial = table.clone(out)
		trial[weakest] = pick.id
		if BonusLogic.steadyIncome(trial, pets, active, huddleIncome, offered) <= before then
			break
		end
		out = trial
		kept[pick.id] = true
	end
	local changed = false
	for key, uid in exhibit do
		if out[key] ~= uid then
			changed = true
		end
	end
	for key, uid in out do
		if exhibit[key] ~= uid then
			changed = true
		end
	end
	return out, changed
end

-- Keen nose (R38) ---------------------------------------------------------------------------------

-- A block as Keen nose sees it: public data only (rarity tier, heat, owner, reservation); never Spark.
export type SenseBlock = {
	id: string,
	pos: Vector3,
	tier: number,
	heat: number,
	owner: number, -- 0: shared
	reservedBy: number, -- 0: free
	zone: string,
	cracked: boolean,
}

-- The block Keen nose marks for `userId` standing at `pos` in `zone` with `heat` heater heat: the
-- rarest within `radius` studs that they can thaw now and nobody else reserved, nearest on a tie.
function BonusLogic.senseTarget(
	blocks: { SenseBlock },
	pos: Vector3,
	zone: string?,
	radius: number,
	userId: number,
	heat: number,
	cooling: ((string) -> boolean)?
): string?
	if not zone then
		return nil
	end
	local best: SenseBlock? = nil
	local bestDist = math.huge
	for _, b in blocks do
		if b.cracked or b.zone ~= zone or b.heat > heat then
			continue
		end
		if b.owner ~= 0 and b.owner ~= userId then
			continue
		end
		if b.reservedBy ~= 0 and b.reservedBy ~= userId then
			continue
		end
		local d = (b.pos - pos).Magnitude
		if d > radius then
			continue
		end
		-- This wait belongs to the player, never to the shared list of blocks.
		if cooling and cooling(b.id) then
			continue
		end
		if
			best == nil
			or b.tier > best.tier
			or (b.tier == best.tier and (d < bestDist or (d == bestDist and b.id < best.id)))
		then
			best, bestDist = b, d
		end
	end
	return best and best.id
end

BonusLogic.SENSE_MAX = 64 -- bytes: the longest block id the KeenNose remote carries

-- The block id on the KeenNose remote (iteration 3: sent to the owner alone, no longer a replicated
-- attribute): the server checks what it sends and the client what it gets. A string of 1..SENSE_MAX
-- bytes, else "" (no target).
function BonusLogic.senseId(value: any): string
	if type(value) ~= "string" or #value == 0 or #value > BonusLogic.SENSE_MAX then
		return ""
	end
	return value
end

return BonusLogic
