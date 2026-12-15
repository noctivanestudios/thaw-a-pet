--!strict
-- Huddle reveal, completion, the client view, Follow them and Put on base (GAME_SPEC R37, §3 Huddles,
-- §4 Bonuses, §5 `huddles { s, f }`; HDL-01, HDL-02; spec rev 129). Pure. The catalogue
-- (PetMeta/Huddles) is server-only and is passed in, so nothing here gives a client a hidden huddle.
--
-- * Reveal (rev 56, rev 57): once the player has found (Bestiary, AlbumLogic.isDiscovered) at least
--   max(2, ceil(members / 2)) member species, for good (`huddles[id].s`). REVEAL "all": only when every
--   member is found.
-- * Complete: the first time every member species is found (`huddles[id].f`); the card plays then.
-- * View: a revealed huddle's found members by species id with `owned`, then one empty slot per member
--   never found (no name, id, rarity or zone), its place and how many member species are there now; no
--   counts of hidden huddles.
-- * Follow them (rev 60): one pet of each member species of a follow huddle follows; see `followPlan`.
-- * Put on base (rev 129): one pet of each member species of a base huddle goes on show; see `basePlan`.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PetsConfig = require(ReplicatedStorage.Shared.Config.Pets)
local AlbumLogic = require(ReplicatedStorage.Shared.Logic.AlbumLogic)
local BonusLogic = require(ReplicatedStorage.Shared.Logic.BonusLogic)
local EconomyLogic = require(ReplicatedStorage.Shared.Logic.EconomyLogic)
local ExhibitLogic = require(ReplicatedStorage.Shared.Logic.ExhibitLogic)
local PlaceLogic = require(ReplicatedStorage.Shared.Logic.PlaceLogic)

local HuddleLogic = {}

export type Def = BonusLogic.HuddleDef
export type Place = BonusLogic.Place
export type Mode = "half" | "all"
export type Stage = "half" | "complete"
export type Event = { id: string, stage: Stage }
export type Entry = { s: number, f: number? }

-- A member as the client sees it: a found species (`id`, `owned`), or an empty table (never found).
export type Member = { id: string?, owned: boolean? }
export type View = {
	id: string,
	name: string,
	kind: string,
	value: number,
	members: { Member },
	place: Place, -- rev 129: "follow" (Follow them) or "base" (Put on base)
	active: boolean,
	complete: boolean,
	placed: number, -- member species in its place now (following, or on show at the base)
	canPlace: boolean, -- every member owned (the Follow them / Put on base button)
}

local function finite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

-- Member species found to reveal a huddle: max(2, ceil(members / 2)) in "half", every member in "all".
function HuddleLogic.need(def: Def, mode: string): number
	local n = #def.members
	if mode == "all" then
		return n
	end
	return math.min(n, math.max(2, math.ceil(n / 2)))
end

function HuddleLogic.foundCount(album: any, def: Def): number
	local n = 0
	for _, sp in def.members do
		if AlbumLogic.isDiscovered(album, sp) then
			n += 1
		end
	end
	return n
end

local function ownedSpecies(pets: any): { [string]: boolean }
	local set: { [string]: boolean } = {}
	if type(pets) == "table" then
		for _, rec in pets do
			if type(rec) == "table" and type(rec.sp) == "string" then
				set[rec.sp] = true
			end
		end
	end
	return set
end

-- Reveals and completes huddles from the found species; returns the new stages in catalogue order
-- (a 2-member huddle gives "half" and "complete" at once). `profile.huddles` is created if missing.
function HuddleLogic.step(profile: any, list: { Def }, mode: string, now: number): { Event }
	if type(profile.huddles) ~= "table" then
		profile.huddles = {}
	end
	local saved = profile.huddles
	local events: { Event } = {}
	for _, def in list do
		local found = HuddleLogic.foundCount(profile.album, def)
		local entry = saved[def.id]
		if entry == nil and found >= HuddleLogic.need(def, mode) then
			entry = { s = now }
			saved[def.id] = entry
			table.insert(events, { id = def.id, stage = "half" })
		end
		if entry ~= nil and entry.f == nil and found >= #def.members then
			entry.f = now
			table.insert(events, { id = def.id, stage = "complete" })
		end
	end
	return events
end

-- Repairs a loaded `huddles` table (§5, rev 55): a key that is not a catalogue id or a value without a
-- number `s` is dropped; a non-number `f` is removed. Returns the repaired field names.
function HuddleLogic.sanitize(data: any, byId: { [string]: any }): { string }
	local repaired: { string } = {}
	if data.huddles == nil then
		return repaired -- Reconcile fills {}
	end
	if type(data.huddles) ~= "table" then
		data.huddles = {}
		table.insert(repaired, "huddles")
		return repaired
	end
	for id, entry in data.huddles do
		if type(id) ~= "string" or byId[id] == nil or type(entry) ~= "table" or not finite(entry.s) then
			data.huddles[id] = nil
			table.insert(repaired, `huddles[{tostring(id)}]`)
		elseif entry.f ~= nil and not finite(entry.f) then
			entry.f = nil
			table.insert(repaired, `huddles[{id}].f`)
		end
	end
	return repaired
end

-- The client's view of one revealed huddle (nil when it is not revealed). `sets`: the species in each
-- place now (BonusLogic.placeSets, offered pets excluded by the caller); a missing set counts as empty.
function HuddleLogic.view(profile: any, def: Def, sets: any): View?
	local entry: any = if type(profile.huddles) == "table" then profile.huddles[def.id] else nil
	if type(entry) ~= "table" then
		return nil
	end
	local place: Place = BonusLogic.placeOf(def)
	local here: { [string]: boolean } = if type(sets) == "table" and type(sets[place]) == "table"
		then sets[place]
		else {}
	local owned = ownedSpecies(profile.pets)
	local members: { Member } = {}
	local empty = 0
	local count = 0
	local all = true
	for _, sp in def.members do
		if here[sp] then
			count += 1
		end
		if not owned[sp] then
			all = false
		end
		if AlbumLogic.isDiscovered(profile.album, sp) then
			table.insert(members, { id = sp, owned = owned[sp] == true })
		else
			empty += 1
		end
	end
	for _ = 1, empty do
		table.insert(members, {})
	end
	local out: View = {
		id = def.id,
		name = def.name,
		kind = def.kind :: string,
		value = BonusLogic.huddleValue(def),
		members = members,
		place = place,
		active = count == #def.members,
		complete = entry.f ~= nil,
		placed = count,
		canPlace = all,
	}
	return out
end

-- Every revealed huddle's view, catalogue order.
function HuddleLogic.views(profile: any, list: { Def }, sets: any): { View }
	local out: { View } = {}
	for _, def in list do
		local v = HuddleLogic.view(profile, def, sets)
		if v then
			table.insert(out, v)
		end
	end
	return out
end

-- Shared by Follow them and Put on base ----------------------------------------------------------

local function incomeOf(rec: any): number
	local sp = PetsConfig.byId[rec.sp]
	return if sp then EconomyLogic.petIncome(rec, sp) else 0
end

-- The revealed huddle `id` of the catalogue, or nil.
local function revealed(profile: any, list: { Def }, id: string): Def?
	local saved: any = if type(profile.huddles) == "table" then profile.huddles[id] else nil
	if type(saved) ~= "table" then
		return nil
	end
	for _, d in list do
		if d.id == id then
			return d
		end
	end
	return nil
end

-- Common checks: "hidden" (unknown or unrevealed id; the same reason, so the reply never tells a
-- catalogue id from a made-up one), "place" (the huddle acts from the other place: the client offers
-- only the matching button, so only a forged request gets this), "members" (a member species not owned).
local function check(profile: any, list: { Def }, id: string, place: Place): (Def?, string?)
	local def = revealed(profile, list, id)
	if not def then
		return nil, "hidden"
	end
	if BonusLogic.placeOf(def) ~= place then
		return nil, "place"
	end
	local owned = ownedSpecies(profile.pets)
	for _, sp in def.members do
		if not owned[sp] then
			return nil, "members"
		end
	end
	return def, nil
end

-- Follow them --------------------------------------------------------------------------------------

export type Plan = { add: { string }, remove: { string } }

export type FollowContext = {
	list: { Def }, -- the catalogue (other active huddles are never broken)
	offered: { [string]: boolean }?, -- pets in the open trade (never moved)
	skilled: { [string]: boolean }?, -- followers whose skill counts now (replaced last)
	active: number?, -- active exhibit slots (rev 129: a copy an active base huddle counts is taken last)
}

-- What HuddleFollow(id) does, or the refusal: "hidden", "place" (a base huddle), "members", "trade"
-- (every copy of a needed member is offered), "slots" (too few free and replaceable slots).
-- Members already following stay. A needed member comes from a stored copy (most stars, then income),
-- else the lowest-income copy on show (its slot stays empty, R40; rev 129: a copy an active base huddle
-- counts only when no other copy is on show). Free follow slots fill first, then followers outside every
-- other active follow huddle are stored: those without a counting skill first, then the longest-following.
function HuddleLogic.followPlan(profile: any, id: string, ctx: FollowContext): (Plan?, string?)
	local def, why = check(profile, ctx.list, id, "follow")
	if not def then
		return nil, why
	end
	local offered = ctx.offered or {}
	local pets = if type(profile.pets) == "table" then profile.pets else {}
	local followers: { string } = if type(profile.followers) == "table" then profile.followers else {}
	local followingSp: { [string]: boolean } = {}
	for _, uid in followers do
		local rec = pets[uid]
		if type(rec) == "table" then
			followingSp[rec.sp] = true
		end
	end
	local held = BonusLogic.baseKeep(profile, ctx.list, ctx.active or math.huge, ctx.offered)
	local add: { string } = {}
	for _, sp in def.members do
		if followingSp[sp] then
			continue
		end
		local stored: string? = nil
		local shown: string? = nil
		for uid, rec in pets do
			if type(rec) ~= "table" or rec.sp ~= sp or offered[uid] then
				continue
			end
			if ExhibitLogic.slotOf(profile.exhibit or {}, uid) ~= nil then
				local better = shown == nil
				if not better then
					local cur = shown :: string
					if (held[uid] == true) ~= (held[cur] == true) then
						better = not held[uid]
					else
						local a, b = incomeOf(rec), incomeOf(pets[cur])
						better = a < b or (a == b and uid < cur)
					end
				end
				if better then
					shown = uid
				end
			elseif stored == nil or BonusLogic.better(uid, rec, stored, pets[stored]) then
				stored = uid
			end
		end
		local pick = stored or shown
		if not pick then
			return nil, "trade"
		end
		table.insert(add, pick)
	end
	local free = PlaceLogic.slots(profile.followSlots) - #followers
	local need = #add - math.max(0, free)
	local remove: { string } = {}
	if need > 0 then
		-- followers of members of this huddle stay; so does anyone in another active follow huddle or offered
		local member: { [string]: boolean } = {}
		for _, sp in def.members do
			member[sp] = true
		end
		local protected: { [string]: boolean } = {}
		for _, other in BonusLogic.activeHuddles(profile, ctx.list, ctx.offered, ctx.active, "follow") do
			if other.id ~= id then
				for _, sp in other.members do
					protected[sp] = true
				end
			end
		end
		local skilled = ctx.skilled or {}
		local candidates: { { uid: string, index: number, skill: boolean } } = {}
		for index, uid in followers do
			local rec = pets[uid]
			local sp = if type(rec) == "table" then rec.sp else ""
			if not member[sp] and not protected[sp] and not offered[uid] then
				table.insert(candidates, { uid = uid, index = index, skill = skilled[uid] == true })
			end
		end
		table.sort(candidates, function(a, b)
			if a.skill ~= b.skill then
				return not a.skill
			end
			return a.index < b.index
		end)
		if #candidates < need then
			return nil, "slots"
		end
		for i = 1, need do
			table.insert(remove, candidates[i].uid)
		end
	end
	return { add = add, remove = remove }, nil
end

-- Applies a plan to the profile (PlaceLogic moves): the removed followers are stored, then each added
-- pet follows (taken off its slot, which stays empty). Returns whether anything moved.
function HuddleLogic.apply(profile: any, plan: Plan): boolean
	local changed = false
	for _, uid in plan.remove do
		if PlaceLogic.unfollow(profile, uid) then
			changed = true
		end
	end
	for _, uid in plan.add do
		local ok, _, moved = PlaceLogic.follow(profile, uid, nil, function()
			return true -- the plan made room: never replace anyone here
		end)
		if ok and moved.changed then
			changed = true
		end
	end
	return changed
end

-- Put on base (rev 129) ----------------------------------------------------------------------------

-- `add[i]` goes on exhibit slot `slots[i]`; `remove` are the pets on show it stores to make room.
export type BasePlan = { add: { string }, slots: { number }, remove: { string } }

export type BaseContext = {
	list: { Def }, -- the catalogue (other active huddles are never broken)
	active: number, -- active exhibit slots (ExhibitLogic: slots 1..active earn)
	offered: { [string]: boolean }?, -- pets in the open trade (never moved)
	skilled: { [string]: boolean }?, -- followers whose skill counts now (taken last)
}

-- What HuddleBase(id) does, or the refusal: "hidden", "place" (a follow huddle), "members", "trade"
-- (every copy of a needed member is offered), "slots" (too few free and replaceable active slots).
-- Members already on an active slot stay. A needed member comes from a stored copy (most stars, then
-- income; a copy on a slot above the active ones counts as stored), else a following copy (one without
-- a counting skill first, then the lowest income); its follow slot stays empty (R40). Free active slots fill first, lowest first; then, as the Pets detail
-- Base does (ExhibitLogic.showTarget), the lowest earners on show are stored, never a pet whose talent
-- counts, a pet an active base huddle counts, a member of this huddle or an offered pet.
function HuddleLogic.basePlan(profile: any, id: string, ctx: BaseContext): (BasePlan?, string?)
	local def, why = check(profile, ctx.list, id, "base")
	if not def then
		return nil, why
	end
	local active = if finite(ctx.active) then math.max(0, math.floor(ctx.active)) else 0
	local offered = ctx.offered or {}
	local skilled = ctx.skilled or {}
	local pets = if type(profile.pets) == "table" then profile.pets else {}
	local exhibit: { [string]: string } = if type(profile.exhibit) == "table" then profile.exhibit else {}
	local function activeSlotOf(uid: string): number?
		local slot = ExhibitLogic.slotOf(exhibit, uid)
		return if slot and slot <= active then slot else nil
	end
	local onShowSp: { [string]: boolean } = {}
	for key, uid in exhibit do
		local slot = ExhibitLogic.slotFromKey(key)
		local rec = pets[uid]
		if slot and slot <= active and type(rec) == "table" and not offered[uid] then
			onShowSp[rec.sp] = true
		end
	end
	local add: { string } = {}
	for _, sp in def.members do
		if onShowSp[sp] then
			continue
		end
		local stored: string? = nil
		local following: string? = nil
		for uid, rec in pets do
			if type(rec) ~= "table" or rec.sp ~= sp or offered[uid] or activeSlotOf(uid) ~= nil then
				continue
			end
			if PlaceLogic.isFollowing(profile, uid) then
				-- a follower without a counting skill first, then the lowest income
				local better = following == nil
				if not better then
					local cur = following :: string
					if (skilled[uid] == true) ~= (skilled[cur] == true) then
						better = not skilled[uid]
					else
						local a, b = incomeOf(rec), incomeOf(pets[cur])
						better = a < b or (a == b and uid < cur)
					end
				end
				if better then
					following = uid
				end
			elseif stored == nil or BonusLogic.better(uid, rec, stored, pets[stored]) then
				stored = uid
			end
		end
		local pick = stored or following
		if not pick then
			return nil, "trade"
		end
		table.insert(add, pick)
	end
	-- free active slots, lowest first
	local free: { number } = {}
	for slot = 1, active do
		local uid = exhibit[tostring(slot)]
		if uid == nil or type(pets[uid]) ~= "table" then
			table.insert(free, slot)
		end
	end
	local remove: { string } = {}
	local targets: { number } = {}
	for i = 1, math.min(#add, #free) do
		targets[i] = free[i]
	end
	local need = #add - #free
	if need > 0 then
		local member: { [string]: boolean } = {}
		for _, sp in def.members do
			member[sp] = true
		end
		local talents = BonusLogic.countingTalents(profile, active, ctx.offered)
		local talentUid: { [string]: boolean } = {}
		for _, t in talents do
			talentUid[t.uid] = true
		end
		local held = BonusLogic.baseKeep(profile, ctx.list, active, ctx.offered)
		local candidates: { { uid: string, slot: number, income: number } } = {}
		for slot = 1, active do
			local uid = exhibit[tostring(slot)]
			local rec = uid and pets[uid]
			if
				uid
				and type(rec) == "table"
				and not member[rec.sp]
				and not talentUid[uid]
				and not held[uid]
				and not offered[uid]
			then
				table.insert(candidates, { uid = uid, slot = slot, income = incomeOf(rec) })
			end
		end
		table.sort(candidates, function(a, b)
			if a.income ~= b.income then
				return a.income < b.income
			end
			return a.uid < b.uid
		end)
		if #candidates < need then
			return nil, "slots"
		end
		for i = 1, need do
			table.insert(remove, candidates[i].uid)
			table.insert(targets, candidates[i].slot)
		end
	end
	return { add = add, slots = targets, remove = remove }, nil
end

-- Applies a base plan to the profile: the removed pets are stored (their slots are taken at once), then
-- each added pet stops following (R40), leaves any other slot and goes on its slot. Returns whether
-- anything moved and whether the followers changed.
function HuddleLogic.applyBase(profile: any, plan: BasePlan): (boolean, boolean)
	if type(profile.exhibit) ~= "table" then
		profile.exhibit = {}
	end
	local changed, followers = false, false
	for _, uid in plan.remove do
		local moved = PlaceLogic.store(profile, uid)
		changed = changed or moved.changed
	end
	for i, uid in plan.add do
		local slot = plan.slots[i]
		if slot == nil then
			continue
		end
		if PlaceLogic.toShow(profile, uid) then
			followers = true
		end
		PlaceLogic.takeOffShow(profile, uid)
		profile.exhibit[tostring(slot)] = uid
		changed = true
	end
	return changed or followers, followers
end

return HuddleLogic
