--!strict
-- One place per pet (GAME_SPEC R40, rev 60; FOL-01). Every pet is in exactly one place: Following
-- (`profile.followers`, in follow order: index 1 has followed longest, at most `followSlots`), On show
-- (an exhibit slot, R7) or Stored (the collection). Pure rules over a profile-shaped table
-- ({ pets, exhibit, followers, followSlots }) used by the server systems (Systems/Pets, Systems/Exhibit,
-- Data/Migrate) and by the tests' model of the server paths (FOL-01-AC3).
--
-- Moves: Follow takes a pet off its exhibit slot; an exhibit place (Base, a pedestal) stops it
-- following; Store takes it out of both. A slot a move frees stays empty until the next fill (a catch,
-- a join, a bought slot) or Show best: nothing moves by itself. Follow with every follow slot taken
-- replaces the follower that has followed longest and is not in an active huddle (R37; huddles are
-- not built yet, so `inHuddle` is optional); that pet is stored. With one slot this is the old swap.

local EconomyData = require(script.Parent.Parent.Config.EconomyData) :: any

local PlaceLogic = {}

-- follow slots: 1 free, up to 5 bought in Upgrades (§3 Follow slots, FOL-02); the one number lives in
-- EconomyData.follow.max
PlaceLogic.MAX_SLOTS = EconomyData.follow.max :: number

export type Place = "follow" | "show" | "stored"

-- What a move changed: whether anything did, the exhibit slot it freed (left empty), the follower it
-- stored to make room.
export type Moved = { changed: boolean, freedSlot: string?, stored: string? }

local function finite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

-- A follow slot count as stored: a whole number 1..5, the nearest valid one; 1 when not a number.
function PlaceLogic.slots(value: any): number
	if not finite(value) then
		return 1
	end
	return math.clamp(math.floor(value + 0.5), 1, PlaceLogic.MAX_SLOTS)
end

-- The followers list of a profile (an empty list when it is missing or broken).
local function list(profile: any): { string }
	local f = profile.followers
	return if type(f) == "table" then f else {}
end

function PlaceLogic.indexOf(profile: any, uid: string): number?
	return table.find(list(profile), uid)
end

function PlaceLogic.isFollowing(profile: any, uid: string): boolean
	return PlaceLogic.indexOf(profile, uid) ~= nil
end

-- The followers as a set (Keep best, bulk release, the fills).
function PlaceLogic.followerSet(profile: any): { [string]: boolean }
	local set = {}
	for _, id in list(profile) do
		if type(id) == "string" then
			set[id] = true
		end
	end
	return set
end

-- The exhibit slot keys holding `uid`, lowest first.
local function slotsHolding(profile: any, uid: string): { string }
	local out = {}
	if type(profile.exhibit) == "table" then
		for slot, id in profile.exhibit do
			if id == uid and type(slot) == "string" then
				table.insert(out, slot)
			end
		end
	end
	table.sort(out, function(a: string, b: string): boolean
		local na, nb = tonumber(a), tonumber(b)
		if na and nb and na ~= nb then
			return na < nb
		end
		return a < b
	end)
	return out
end

function PlaceLogic.slotOf(profile: any, uid: string): string?
	return slotsHolding(profile, uid)[1]
end

function PlaceLogic.placeOf(profile: any, uid: string): Place
	if PlaceLogic.isFollowing(profile, uid) then
		return "follow"
	elseif PlaceLogic.slotOf(profile, uid) then
		return "show"
	end
	return "stored"
end

-- Stops `uid` following; true when it was a follower.
function PlaceLogic.unfollow(profile: any, uid: string): boolean
	local i = PlaceLogic.indexOf(profile, uid)
	if i then
		table.remove(profile.followers, i)
		return true
	end
	return false
end

-- Takes `uid` off every exhibit slot it holds (the slots stay empty); returns the first one freed.
function PlaceLogic.takeOffShow(profile: any, uid: string): string?
	local held = slotsHolding(profile, uid)
	for _, slot in held do
		profile.exhibit[slot] = nil
	end
	return held[1]
end

-- Follow (`PetFollow(uid, true)`). `trade`: the pets offered in the player's open trade; `inHuddle`:
-- whether a follower belongs to an active huddle (R37, HDL-01). Refusals: "owned" (not a pet of this
-- profile), "trade" (offered in a trade), "slots" (every follower is in an active huddle or offered in
-- the trade, so none can be stored to make room).
function PlaceLogic.follow(
	profile: any,
	uid: string,
	trade: { [string]: boolean }?,
	inHuddle: ((string) -> boolean)?
): (boolean, string?, Moved)
	local none: Moved = { changed = false, freedSlot = nil, stored = nil }
	if type(uid) ~= "string" or type(profile.pets) ~= "table" or type(profile.pets[uid]) ~= "table" then
		return false, "owned", none
	end
	if trade and trade[uid] then
		return false, "trade", none
	end
	if type(profile.followers) ~= "table" then
		profile.followers = {}
	end
	if PlaceLogic.isFollowing(profile, uid) then
		return true, nil, none
	end
	local stored: string? = nil
	if #profile.followers >= PlaceLogic.slots(profile.followSlots) then
		-- a follower offered in the open trade keeps its place until the trade ends (R40; Codex
		-- audit A8: it used to be stored to make room)
		for _, id in profile.followers do
			if not (inHuddle and inHuddle(id)) and not (trade and trade[id]) then
				stored = id
				break
			end
		end
		if not stored then
			return false, "slots", none
		end
		PlaceLogic.unfollow(profile, stored)
	end
	local freed = PlaceLogic.takeOffShow(profile, uid)
	table.insert(profile.followers, uid)
	return true, nil, { changed = true, freedSlot = freed, stored = stored }
end

-- Swap (rev 126, quick follow: `PetFollow(uid, true, out)`): `uid` follows in `out`'s place in the follow
-- order and `out` is stored, in one step; the player chose `out`, so an active huddle does not protect
-- it (R40's automatic pick still skips huddles). Refusals, before anything changes: "owned" (`uid` is not
-- a pet of this profile), "trade" (either pet is offered in the open trade), "swap" (`out` does not
-- follow now: the client's strip was stale). `uid` already following is a no-op; a pet on show leaves its
-- slot, which stays empty.
function PlaceLogic.swap(
	profile: any,
	uid: string,
	out: string,
	trade: { [string]: boolean }?
): (boolean, string?, Moved)
	local none: Moved = { changed = false, freedSlot = nil, stored = nil }
	if type(uid) ~= "string" or type(profile.pets) ~= "table" or type(profile.pets[uid]) ~= "table" then
		return false, "owned", none
	end
	if trade and (trade[uid] or trade[out]) then
		return false, "trade", none
	end
	if PlaceLogic.isFollowing(profile, uid) then
		return true, nil, none
	end
	local at = if type(out) == "string" then PlaceLogic.indexOf(profile, out) else nil
	if not at then
		return false, "swap", none
	end
	local freed = PlaceLogic.takeOffShow(profile, uid)
	profile.followers[at] = uid
	return true, nil, { changed = true, freedSlot = freed, stored = out }
end

-- Rev 63 (§9 FTUE, FTU-01; R40's one exception to "nothing follows by itself"): a profile's first
-- caught pet follows (follow slot 1) instead of going on show. Only when nothing was caught before
-- (`stats.freed` is 0, so once per profile: a rejoin never repeats it), no other pet is in the
-- collection (a pet from a purchase or a trade came first: no) and nothing follows. Call with the pet
-- already in `pets`, before the catch is counted and before the exhibit fill. True when it follows.
function PlaceLogic.followFirstCatch(profile: any, uid: string): boolean
	local stats = profile.stats
	if type(stats) ~= "table" or stats.freed ~= 0 then
		return false
	end
	if type(uid) ~= "string" or type(profile.pets) ~= "table" or type(profile.pets[uid]) ~= "table" then
		return false
	end
	for id in profile.pets do
		if id ~= uid then
			return false
		end
	end
	if #list(profile) > 0 then
		return false
	end
	PlaceLogic.takeOffShow(profile, uid)
	profile.followers = { uid }
	return true
end

-- Store (`PetFollow(uid, false)`, or Store on a pet on show through `ExhibitRemove`): out of both.
function PlaceLogic.store(profile: any, uid: string): Moved
	local was = PlaceLogic.unfollow(profile, uid)
	local freed = PlaceLogic.takeOffShow(profile, uid)
	return { changed = was or freed ~= nil, freedSlot = freed, stored = nil }
end

-- Before a pet goes on show (Base, a pedestal, a fill): it stops following (R40). True when it did.
function PlaceLogic.toShow(profile: any, uid: string): boolean
	return PlaceLogic.unfollow(profile, uid)
end

-- A pet that leaves the collection (a trade, a release, an evolution input): out of every place and
-- out of `pets`. Returns the exhibit slots it freed.
function PlaceLogic.removePet(profile: any, uid: string): { string }
	PlaceLogic.unfollow(profile, uid)
	local held = slotsHolding(profile, uid)
	for _, slot in held do
		profile.exhibit[slot] = nil
	end
	if type(profile.pets) == "table" then
		profile.pets[uid] = nil
	end
	return held
end

-- Where an evolution result goes (R9 with R40): following if an input followed (it takes the place in
-- the follow order of the earliest input), else the lowest exhibit slot an input held, else stored.
-- The inputs are gone from `followers` and the exhibit afterwards; the other slots they held are
-- returned as freed. Call with the result already in `pets`.
function PlaceLogic.placeEvolved(profile: any, inputs: { string }, result: string): (Place, { string })
	local isInput: { [string]: boolean } = {}
	for _, id in inputs do
		isInput[id] = true
	end
	local at: number? = nil
	local kept: { string } = {}
	for _, id in list(profile) do
		if isInput[id] then
			at = at or #kept + 1
		else
			table.insert(kept, id)
		end
	end
	local held: { string } = {}
	for _, id in inputs do
		for _, slot in slotsHolding(profile, id) do
			table.insert(held, slot)
		end
	end
	table.sort(held, function(a: string, b: string): boolean
		local na, nb = tonumber(a), tonumber(b)
		if na and nb and na ~= nb then
			return na < nb
		end
		return a < b
	end)
	for _, slot in held do
		profile.exhibit[slot] = nil
	end
	if at then
		table.insert(kept, at, result)
		profile.followers = kept
		return "follow", held
	end
	profile.followers = kept
	if held[1] then
		profile.exhibit[held[1]] = result
		table.remove(held, 1)
		return "show", held
	end
	return "stored", held
end

-- Follow slots set to `n` (QA followSlots; FOL-02 purchases only add): followers beyond the new count
-- are stored, the latest first (the order is kept). Returns the stored ids.
function PlaceLogic.setSlots(profile: any, n: number): { string }
	profile.followSlots = PlaceLogic.slots(n)
	if type(profile.followers) ~= "table" then
		profile.followers = {}
	end
	local stored = {}
	while #profile.followers > profile.followSlots do
		table.insert(stored, table.remove(profile.followers) :: string)
	end
	return stored
end

-- Load repair (Data/Migrate.sanitize, every load): `followSlots` becomes a whole number 1..5 (the
-- nearest valid one, 1 when not a number); `followers` keeps only strings that are owned pets, not on
-- the exhibit, each once, in their order, at most `followSlots`. Returns the repaired field names.
function PlaceLogic.repair(data: any): { string }
	local repaired = {}
	local slots = PlaceLogic.slots(data.followSlots)
	if data.followSlots ~= slots then
		data.followSlots = slots
		table.insert(repaired, "followSlots")
	end
	local shown: { [string]: boolean } = {}
	if type(data.exhibit) == "table" then
		for _, id in data.exhibit do
			if type(id) == "string" then
				shown[id] = true
			end
		end
	end
	local pets = if type(data.pets) == "table" then data.pets else {}
	if type(data.followers) ~= "table" then
		data.followers = {}
		table.insert(repaired, "followers")
		return repaired
	end
	local out: { string } = {}
	local seen: { [string]: boolean } = {}
	for k, id in data.followers do
		local why: string? = nil
		if type(k) ~= "number" or type(id) ~= "string" then
			why = "not an id"
		elseif seen[id] then
			why = "duplicate"
		elseif type(pets[id]) ~= "table" then
			why = "not owned"
		elseif shown[id] then
			why = "on show"
		elseif #out >= slots then
			why = "over slots"
		end
		if why then
			table.insert(repaired, `followers[{tostring(k)}] {why}`)
		else
			seen[id] = true
			table.insert(out, id)
		end
	end
	data.followers = out
	return repaired
end

-- The Pets detail's place row (rev 60, §8; FOL-01-AC4): the pet's current place and which of Follow,
-- Base and Store can move it. The current place's button is highlighted and inert; a pet offered in a
-- trade has the whole row disabled; Base needs an active exhibit slot. `guards` is PetLogic.guards.
export type Control = { current: Place?, offered: boolean, follow: boolean, base: boolean, store: boolean }

function PlaceLogic.control(
	guards: {
		followers: { [string]: boolean },
		exhibit: { [string]: boolean },
		trade: { [string]: boolean }?,
	},
	id: string?,
	owned: boolean,
	activeSlots: number
): Control
	if not id or not owned then
		return { current = nil, offered = false, follow = false, base = false, store = false }
	end
	local current: Place = if guards.followers[id] then "follow" elseif guards.exhibit[id] then "show" else "stored"
	local offered = guards.trade ~= nil and guards.trade[id] == true
	local free = not offered
	return {
		current = current,
		offered = offered,
		follow = free and current ~= "follow",
		base = free and current ~= "show" and activeSlots > 0,
		store = free and current ~= "stored",
	}
end

-- Version 2 -> 3 (Data/Migrate): `followers` holds the old `follower` when that is an owned pet that is
-- not on the exhibit (a pet saved as both stays on show and stops following); one follow slot. A second
-- run (no `follower` key, a followers list) keeps what the first one made.
function PlaceLogic.migrateFollower(data: any)
	local old = data.follower
	if old == nil and type(data.followers) == "table" then
		data.followSlots = PlaceLogic.slots(data.followSlots)
		return
	end
	local followers: { string } = {}
	if type(old) == "string" and old ~= "" and type(data.pets) == "table" and type(data.pets[old]) == "table" then
		local onShow = false
		if type(data.exhibit) == "table" then
			for _, id in data.exhibit do
				if id == old then
					onShow = true
				end
			end
		end
		if not onShow then
			table.insert(followers, old)
		end
	end
	data.followers = followers
	data.followSlots = 1
	data.follower = nil
end

return PlaceLogic
