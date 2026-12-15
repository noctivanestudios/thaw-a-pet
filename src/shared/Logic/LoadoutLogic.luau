--!strict
-- Pet builds (spec rev 133, FOL-06; owner 2026-12-08: "quick builds for the pets that follow you and the
-- ones that stand on the base, ready-made sets, so you don't have to scroll the inventory and pick every
-- time"). Pure rules over a profile-shaped table ({ pets, followers, followSlots, exhibit, loadouts }),
-- used by Systems/Loadouts (the server), the Pets panel's Builds step (the client's view) and the tests.
--
-- A player has SETS saved builds of each kind: Follow builds (the pets that follow) and Base builds (the
-- pets on show on the active exhibit slots). Saving copies what is in that place now, as the server holds
-- it (the client never sends uids). Applying puts the build's pets in that place in one step:
-- * A saved pet that left the collection (released, evolved, traded) is skipped ("missing"); one offered
--   in an open trade stays where it is ("offered"); one beyond the slots the player has now is left out
--   ("over"), the build's order deciding which go in.
-- * Other pets move out only to make room, so a build smaller than the slots (a missing pet, slots bought
--   since) never empties a slot that held a pet. Follow: the longest-following non-build follower makes
--   room first (R40's order). Base: a free active slot first, then the lowest earner that is not in the
--   build. A pet offered in a trade keeps its place (R40).
-- * The moves are R40's (Follow takes a pet off its exhibit slot and Base stops it following; the slot it
--   leaves stays empty until the next fill), applied by the same code as Follow them / Put on base
--   (HuddleLogic.apply / applyBase).

local ExhibitLogic = require(script.Parent.ExhibitLogic)
local HuddleLogic = require(script.Parent.HuddleLogic)
local PlaceLogic = require(script.Parent.PlaceLogic)

local LoadoutLogic = {}

export type Kind = "follow" | "base"
export type Loadouts = { follow: { { string } }, base: { { string } } }

LoadoutLogic.SETS = 3
LoadoutLogic.KINDS = { "follow", "base" } :: { Kind }
-- the most pets a build of each kind holds: every follow slot, every exhibit slot
LoadoutLogic.MAX = { follow = PlaceLogic.MAX_SLOTS, base = ExhibitLogic.MAX_SLOTS } :: { [string]: number }
LoadoutLogic.UID_MAX = ExhibitLogic.UID_MAX

-- PetLoadout(action, kind, index): Guard argument specs (Net/Validate), no extra arguments.
LoadoutLogic.REMOTE = "PetLoadout"
LoadoutLogic.ACTIONS = { save = true, apply = true, clear = true } :: { [string]: boolean }
LoadoutLogic.KIND_SET = { follow = true, base = true } :: { [string]: boolean }
LoadoutLogic.ARG_SPECS = {
	{ kind = "enum", options = LoadoutLogic.ACTIONS },
	{ kind = "enum", options = LoadoutLogic.KIND_SET },
	{ kind = "int", min = 1, max = LoadoutLogic.SETS },
} :: { any }

local function finite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

local function isUid(value: any): boolean
	return type(value) == "string" and #value > 0 and #value <= LoadoutLogic.UID_MAX
end

function LoadoutLogic.isKind(value: any): boolean
	return type(value) == "string" and LoadoutLogic.KIND_SET[value] == true
end

function LoadoutLogic.isIndex(value: any): boolean
	return finite(value) and math.floor(value) == value and value >= 1 and value <= LoadoutLogic.SETS
end

-- SETS empty builds of each kind (the template and the migration).
function LoadoutLogic.empty(): Loadouts
	local out: Loadouts = { follow = {}, base = {} }
	for _ = 1, LoadoutLogic.SETS do
		table.insert(out.follow, {})
		table.insert(out.base, {})
	end
	return out
end

-- A build as stored: uids only, each once, at most `max`, in order. Returns the list and whether it changed.
local function clean(set: any, max: number): ({ string }, boolean)
	if type(set) ~= "table" then
		return {}, true
	end
	local out: { string } = {}
	local seen: { [string]: boolean } = {}
	local changed = false
	local n, length = 0, #set
	for k in set do
		n += 1
		if type(k) ~= "number" or k < 1 or k > length or math.floor(k) ~= k then
			changed = true
			break
		end
	end
	local keys: { number }? = nil
	if changed or n ~= length then
		-- A hole ends ipairs early. Compact only malformed arrays, walking stored keys
		-- rather than every index up to a potentially enormous last key.
		local indices: { number } = {}
		for k in set do
			if finite(k) and k >= 1 and math.floor(k) == k then
				table.insert(indices, k)
			end
		end
		table.sort(indices)
		keys = indices
		changed = true
	end
	for i = 1, if keys then #keys else length do
		local uid = set[if keys then keys[i] else i]
		if not isUid(uid) or seen[uid] or #out >= max then
			changed = true
		else
			seen[uid] = true
			table.insert(out, uid)
		end
	end
	return out, changed
end

-- Load repair (Data/Migrate.sanitize, every load): `loadouts` holds exactly `follow` and `base`, each SETS
-- builds of uids (each once, at most MAX of its kind). A saved pet that is no longer owned stays in its
-- build (applying skips it). Written in place; returns the repaired field names.
function LoadoutLogic.repair(data: any): { string }
	local repaired: { string } = {}
	if type(data.loadouts) ~= "table" then
		data.loadouts = LoadoutLogic.empty()
		table.insert(repaired, "loadouts")
		return repaired
	end
	local l = data.loadouts
	local keys = {}
	for key in l do
		table.insert(keys, key)
	end
	for _, key in keys do
		if not LoadoutLogic.isKind(key) then
			l[key] = nil
			table.insert(repaired, `loadouts[{tostring(key)}]`)
		end
	end
	for _, kind in LoadoutLogic.KINDS do
		local sets = l[kind]
		if type(sets) ~= "table" then
			sets = {}
			l[kind] = sets
			table.insert(repaired, `loadouts.{kind}`)
		end
		local setKeys = {}
		for k in sets do
			table.insert(setKeys, k)
		end
		for _, k in setKeys do
			if not LoadoutLogic.isIndex(k) then
				sets[k] = nil
				table.insert(repaired, `loadouts.{kind}[{tostring(k)}]`)
			end
		end
		for i = 1, LoadoutLogic.SETS do
			local list, changed = clean(sets[i], LoadoutLogic.MAX[kind])
			if changed then
				sets[i] = list
				table.insert(repaired, `loadouts.{kind}[{i}]`)
			end
		end
	end
	return repaired
end

-- A copy of the builds for the client's state (Sync): plain arrays, nothing else.
function LoadoutLogic.copy(loadouts: any): Loadouts
	local out = LoadoutLogic.empty()
	if type(loadouts) ~= "table" then
		return out
	end
	for _, kind in LoadoutLogic.KINDS do
		local sets = loadouts[kind]
		if type(sets) == "table" then
			for i = 1, LoadoutLogic.SETS do
				out[kind][i] = (clean(sets[i], LoadoutLogic.MAX[kind]))
			end
		end
	end
	return out
end

-- The build `index` of `kind` in a profile-shaped table (an empty list when it is missing or broken).
function LoadoutLogic.get(profile: any, kind: string, index: number): { string }
	local l = profile.loadouts
	local sets = if type(l) == "table" then l[kind] else nil
	local set = if type(sets) == "table" then sets[index] else nil
	return (clean(set, LoadoutLogic.MAX[kind] or 0))
end

-- Replace just the saved list. Never mutate the live roster or the pets it references.
function LoadoutLogic.clear(profile: any, kind: string, index: number): boolean
	if not LoadoutLogic.isKind(kind) or not LoadoutLogic.isIndex(index) then
		return false
	end
	local sets = if type(profile.loadouts) == "table" then profile.loadouts[kind] else nil
	if type(sets) ~= "table" or type(sets[index]) ~= "table" or #sets[index] == 0 then
		return false
	end
	sets[index] = {}
	return true
end

local function petsOf(profile: any): { [string]: any }
	return if type(profile.pets) == "table" then profile.pets else {}
end

local function exhibitOf(profile: any): { [string]: string }
	return if type(profile.exhibit) == "table" then profile.exhibit else {}
end

local function followersOf(profile: any): { string }
	local out: { string } = {}
	if type(profile.followers) == "table" then
		for _, uid in profile.followers do
			if type(uid) == "string" then
				table.insert(out, uid)
			end
		end
	end
	return out
end

local function activeOf(active: any): number
	return if finite(active) then math.max(0, math.floor(active)) else 0
end

-- The pets on the active exhibit slots, slot 1 first (an empty slot or a pet that is not owned skipped).
local function onShow(profile: any, active: number): { string }
	local out: { string } = {}
	local pets, exhibit = petsOf(profile), exhibitOf(profile)
	for slot = 1, active do
		local uid = exhibit[tostring(slot)]
		if type(uid) == "string" and type(pets[uid]) == "table" and not table.find(out, uid) then
			table.insert(out, uid)
		end
	end
	return out
end

-- What Save stores: the followers in follow order, or the pets on the active slots in slot order (owned
-- pets only, at most MAX of the kind). Empty when nothing is in that place.
function LoadoutLogic.snapshot(profile: any, kind: string, active: number?): { string }
	local list: { string } = {}
	if kind == "follow" then
		local pets = petsOf(profile)
		for _, uid in followersOf(profile) do
			if type(pets[uid]) == "table" and not table.find(list, uid) then
				table.insert(list, uid)
			end
		end
	elseif kind == "base" then
		list = onShow(profile, activeOf(active))
	end
	while #list > (LoadoutLogic.MAX[kind] or 0) do
		table.remove(list)
	end
	return list
end

-- How many of a build's pets the collection still holds (the Builds step: an empty build is dimmed).
function LoadoutLogic.present(set: { string }, pets: { [string]: any }): number
	local n = 0
	local seen: { [string]: boolean } = {}
	for _, uid in set do
		if type(uid) == "string" and not seen[uid] and type(pets[uid]) == "table" then
			seen[uid] = true
			n += 1
		end
	end
	return n
end

export type Ctx = {
	active: number, -- active exhibit slots (Base builds; ExhibitLogic: slots 1..active earn)
	trade: { [string]: boolean }?, -- pets offered in an open trade or a pending trade's gives (never moved)
	incomeOf: ((record: any) -> number)?, -- a pet's own income/s: the lowest earner makes room first
}

-- What applying a build does. `want`: the build's pets that are in that place afterwards (build order);
-- `add`: those that move there; `remove`: the pets stored to make room; `slots` (Base): add[i] goes on
-- exhibit slot slots[i]. `missing` / `offered` / `over`: the build's pets left out (gone, in a trade,
-- beyond the slots).
export type Plan = {
	kind: Kind,
	want: { string },
	add: { string },
	remove: { string },
	slots: { number },
	missing: number,
	offered: number,
	over: number,
}

-- The build's pets that can move: owned, each once, not offered (counted as missing / offered).
local function usable(
	set: { string },
	pets: { [string]: any },
	trade: { [string]: boolean }
): ({ string }, number, number)
	local want: { string } = {}
	local seen: { [string]: boolean } = {}
	local missing, offered = 0, 0
	for _, uid in set do
		if type(uid) ~= "string" or seen[uid] then
			continue
		end
		seen[uid] = true
		if type(pets[uid]) ~= "table" then
			missing += 1
		elseif trade[uid] then
			offered += 1
		else
			table.insert(want, uid)
		end
	end
	return want, missing, offered
end

local function setOf(list: { string }): { [string]: boolean }
	local out: { [string]: boolean } = {}
	for _, uid in list do
		out[uid] = true
	end
	return out
end

local function planFollow(profile: any, set: { string }, trade: { [string]: boolean }): Plan
	local pets = petsOf(profile)
	local followers = followersOf(profile)
	local slots = PlaceLogic.slots(profile.followSlots)
	local want, missing, offered = usable(set, pets, trade)
	-- a follower offered in a trade keeps its place (R40): its slot is not the build's
	local held = 0
	for _, uid in followers do
		if trade[uid] then
			held += 1
		end
	end
	local cap = math.max(0, slots - held)
	local over = math.max(0, #want - cap)
	while #want > cap do
		table.remove(want)
	end
	local wanted = setOf(want)
	local following = setOf(followers)
	local add: { string } = {}
	for _, uid in want do
		if not following[uid] then
			table.insert(add, uid)
		end
	end
	-- room: free slots first, then the longest-following followers outside the build (never one offered)
	local need = #add - (slots - #followers)
	local remove: { string } = {}
	if need > 0 then
		for _, uid in followers do
			if #remove >= need then
				break
			end
			if not wanted[uid] and not trade[uid] then
				table.insert(remove, uid)
			end
		end
	end
	return {
		kind = "follow",
		want = want,
		add = add,
		remove = remove,
		slots = {},
		missing = missing,
		offered = offered,
		over = over,
	}
end

local function planBase(profile: any, set: { string }, ctx: Ctx, trade: { [string]: boolean }): Plan
	local pets = petsOf(profile)
	local exhibit = exhibitOf(profile)
	local active = activeOf(ctx.active)
	local incomeOf = ctx.incomeOf or function(_: any): number
		return 0
	end
	local want, missing, offered = usable(set, pets, trade)
	-- a pet on show offered in a trade keeps its slot (R40): that slot is not the build's
	local held = 0
	for slot = 1, active do
		local uid = exhibit[tostring(slot)]
		if type(uid) == "string" and type(pets[uid]) == "table" and trade[uid] then
			held += 1
		end
	end
	local cap = math.max(0, active - held)
	local over = math.max(0, #want - cap)
	while #want > cap do
		table.remove(want)
	end
	local wanted = setOf(want)
	-- a build pet already on an active slot stays there; the others need one
	local add: { string } = {}
	for _, uid in want do
		local slot = ExhibitLogic.slotOf(exhibit, uid)
		if not (slot and slot <= active) then
			table.insert(add, uid)
		end
	end
	-- free active slots, lowest first; then the lowest earners outside the build (never one offered)
	local free: { number } = {}
	local candidates: { { uid: string, slot: number, income: number } } = {}
	for slot = 1, active do
		local uid = exhibit[tostring(slot)]
		if type(uid) ~= "string" or type(pets[uid]) ~= "table" then
			table.insert(free, slot)
		elseif not wanted[uid] and not trade[uid] then
			local income = incomeOf(pets[uid])
			table.insert(candidates, { uid = uid, slot = slot, income = if finite(income) then income else 0 })
		end
	end
	table.sort(candidates, function(a, b)
		if a.income ~= b.income then
			return a.income < b.income
		end
		return a.slot > b.slot -- a tie keeps the front slots
	end)
	local slots: { number } = {}
	local remove: { string } = {}
	for i = 1, #add do
		if free[i] then
			slots[i] = free[i]
		else
			local c = candidates[i - #free]
			if not c then
				break -- never expected: a build pet on two slots (the load repair prevents it)
			end
			table.insert(remove, c.uid)
			slots[i] = c.slot
		end
	end
	return {
		kind = "base",
		want = want,
		add = add,
		remove = remove,
		slots = slots,
		missing = missing,
		offered = offered,
		over = over,
	}
end

-- The plan for applying `set` as a build of `kind` (no changes to the profile).
function LoadoutLogic.plan(profile: any, kind: Kind, set: { string }, ctx: Ctx): Plan
	local trade = ctx.trade or {}
	if kind == "base" then
		return planBase(profile, set, ctx, trade)
	end
	return planFollow(profile, set, trade)
end

-- Applies a plan in one step (the moves of Follow them / Put on base). Returns whether anything moved
-- and whether the followers changed.
function LoadoutLogic.apply(profile: any, plan: Plan): (boolean, boolean)
	if #plan.add == 0 and #plan.remove == 0 then
		return false, false
	end
	if plan.kind == "base" then
		return HuddleLogic.applyBase(profile, { add = plan.add, slots = plan.slots, remove = plan.remove })
	end
	local changed = HuddleLogic.apply(profile, { add = plan.add, remove = plan.remove })
	return changed, changed
end

-- Whether a build is in place now (the Builds step marks it): it has a pet the collection holds and every
-- such pet that fits the slots is in its place (following, or on an active slot). Pets in a trade count
-- as they stand.
function LoadoutLogic.isCurrent(profile: any, kind: string, set: { string }, active: number?): boolean
	local pets = petsOf(profile)
	local want = (usable(set, pets, {}))
	if #want == 0 then
		return false
	end
	if kind == "follow" then
		local following = setOf(followersOf(profile))
		local cap = PlaceLogic.slots(profile.followSlots)
		for i, uid in want do
			if i > cap then
				break
			end
			if not following[uid] then
				return false
			end
		end
		return true
	end
	local cap = activeOf(active)
	if cap == 0 then
		return false
	end
	local shown = setOf(onShow(profile, cap))
	for i, uid in want do
		if i > cap then
			break
		end
		if not shown[uid] then
			return false
		end
	end
	return true
end

return LoadoutLogic
