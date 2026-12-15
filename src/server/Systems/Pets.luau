--!strict
-- The pet collection (GAME_SPEC §4 Pets, R6, R7, R9, R10, R15): grants with unique instance ids,
-- album discovery, lock, following (PetFollow, R40), bulk release and evolution. Every pet ever created goes through
-- `grant`. Argument, release and evolution rules are pure in Shared/Logic/PetLogic (PET-01, PET-02).

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Biomes = require(ReplicatedStorage.Shared.Config.Biomes)
local PetsConfig = require(ReplicatedStorage.Shared.Config.Pets)
local Economy = require(ReplicatedStorage.Shared.Config.Economy)
local Net = require(ReplicatedStorage.Shared.Net)
local PetLogic = require(ReplicatedStorage.Shared.Logic.PetLogic)
local Mastery = require(ReplicatedStorage.Shared.Logic.SpeciesMastery)
local SparkLogic = require(ReplicatedStorage.Shared.Logic.SparkLogic)
local PetNameLogic = require(ReplicatedStorage.Shared.Logic.PetNameLogic)
local PlaceLogic = require(ReplicatedStorage.Shared.Logic.PlaceLogic)
local Validate = require(script.Parent.Parent.Net.Validate)
local RateLimit = require(script.Parent.Parent.Net.RateLimit)
local Contracts = require(script.Parent.Parent.Net.Contracts) -- SAFE-01: PetFollow's rate and specs
local Provenance = require(script.Parent.Parent.Data.PetProvenance)
local PlayerData = require(script.Parent.Parent.Data.PlayerData)
local Sync = require(script.Parent.Sync)
local Exhibit = require(script.Parent.Exhibit) -- PET-02: evolution refills freed slots; Exhibit never requires Pets
local Analytics = require(script.Parent.Parent.Analytics)
local KillSwitch = require(script.Parent.KillSwitch) -- spec rev 166 (SAFE-05): `release`, `evolve` switches

local Pets = {}

-- `sk`: the Spark grade (R26). A prize's roll always has one (Systems/Ice); a grant without one (QA
-- without a grade) gets C+, as a pre-Spark pet does on load (§5).
export type Roll = { sp: string, sz: number, va: string, stars: number?, sk: number? }

local grantedHooks: { (Player, any, boolean) -> () } = {}
local removedHooks: { (Player, string) -> () } = {}

function Pets.onGranted(callback: (Player, any, boolean) -> ())
	table.insert(grantedHooks, callback)
end

function Pets.onRemoved(callback: (Player, string) -> ())
	table.insert(removedHooks, callback)
end

-- Spec rev 164 (ANL-01): the record of a pet that left and how ("release", "evolve", "delete"); trades
-- report their own (Systems/Trade). Hooks run after the change, with the record as it was.
local lostHooks: { (Player, any, string) -> () } = {}
function Pets.onLost(callback: (Player, any, string) -> ())
	table.insert(lostHooks, callback)
end

local function lost(player: Player, records: { any }, how: string)
	for _, record in records do
		for _, hook in lostHooks do
			task.spawn(hook, player, record, how)
		end
	end
end

-- Spec rev 147 (R46, SCAR-04): told, deferred, of every profile that just found a species new to it
-- (catch, event or comet grant, trade, QA): Systems/Zones checks the Heartwood's rule there.
local discoveredHooks: { (any) -> () } = {}
function Pets.onDiscovered(callback: (any) -> ())
	table.insert(discoveredHooks, callback)
end

function Pets.count(profile: any): number
	local n = 0
	for _ in profile.pets do
		n += 1
	end
	return n
end

function Pets.hasRoom(player: Player, extra: number?): boolean
	local profile = PlayerData.get(player)
	return profile ~= nil and Pets.count(profile) + (extra or 1) <= Economy.COLLECTION_CAP
end

-- Variant keys used by the album ("frost", "golden", "crystal", rev 110 "starfall"). Size is continuous since rev 3
-- (ICE-01) and is not an album key; CNT-02 decides whether size bands become one. Rev 51: no season
-- stamp key ("s1") any more (Data/Migrate drops a saved one).
function Pets.variantKeys(roll: Roll): { string }
	local keys = {}
	if roll.va ~= "normal" then
		table.insert(keys, roll.va)
	end
	return keys
end

-- Marks discovery; returns true when the species is new to this player (lifetime).
function Pets.discover(profile: any, roll: Roll): boolean
	local entry = profile.album[roll.sp]
	local isNew = false
	if not entry then
		entry = { d = true, v = {} }
		profile.album[roll.sp] = entry
		isNew = true
	elseif not entry.d then
		entry.d = true
		isNew = true
	end
	if type(entry.v) ~= "table" then
		entry.v = {} -- an entry saved without its variant set must not break a grant or an evolution
	end
	entry.v.base = true
	for _, key in Pets.variantKeys(roll) do
		entry.v[key] = true
	end
	if isNew then
		for _, hook in discoveredHooks do
			task.defer(hook, profile) -- after this grant or trade has finished applying
		end
	end
	return isNew
end

-- The one place a pet record is made (grant and evolution): a new record with an id unique in the
-- collection. No side effects; the caller inserts it and then calls `announce`. `zone` is the biome a
-- caught pet came from (`zn`, shown in the Pets panel; 2026-12-04, records before that have none).
-- Spec rev 128 (R15): no purchase grants a pet, so every new record has `bd = false`; a record saved
-- bound before rev 128 keeps it (untradable, R15).
local function newRecord(profile: any, roll: Roll, src: string, zone: string?, audit: string?): any
	local id = HttpService:GenerateGUID(false)
	while profile.pets[id] ~= nil do
		id = HttpService:GenerateGUID(false)
	end
	local now = os.time()
	return {
		pv = Provenance.origin(src, now, zone, game.JobId, nil, audit),
		id = id,
		sp = roll.sp,
		sz = roll.sz,
		va = roll.va,
		stars = roll.stars or 1,
		sk = SparkLogic.sanitize(roll.sk), -- fixed for life (R26)
		lk = false,
		bd = false,
		src = src,
		at = now,
		zn = if type(zone) == "string" and Biomes.byId[zone] then zone else nil,
	}
end

-- Tells the owner's client and the granted hooks about a record that is already in the profile.
local function announce(player: Player, record: any, isNew: boolean)
	Sync.petAdded(player, record)
	Sync.markDirty(player)
	for _, hook in grantedHooks do
		task.spawn(hook, player, record, isNew)
	end
end

-- Creates a pet in the player's collection. Callers check `hasRoom` first (R6 refuses before the
-- source is consumed). `zone`: the biome it was caught in (server data; ignored unless a biome id).
-- Returns the record and whether the species is new, or nil when full. Spec rev 159: a shelved species
-- (Config/Pets.SHELVED) is never granted, whatever the source (nil, as for an unknown id).
function Pets.grant(player: Player, roll: Roll, src: string, zone: string?, audit: string?): (any?, boolean)
	local profile = PlayerData.get(player)
	if not profile or not PetsConfig.listed(roll.sp) then
		return nil, false
	end
	if Pets.count(profile) >= Economy.COLLECTION_CAP then
		return nil, false
	end
	local record = newRecord(profile, roll, src, zone, audit)
	profile.pets[record.id] = record
	local isNew = Pets.discover(profile, roll)
	if isNew then
		Analytics.custom(player, "NewSpecies", 1, { roll.sp })
	end
	Pets.noteBest(player, profile, record)
	announce(player, record, isNew)
	return record, isNew
end

-- The album keeps the best Spark grade per species (§5 `album[sp].b`, rev 39): raised by every pet
-- that joins the collection, never lowered (release, trade and evolution inputs leave it). A best
-- that beats an earlier one logs `SparkBest` (§12; the first pet of a species sets it silently).
function Pets.noteBest(player: Player, profile: any, record: any)
	local rose, before = SparkLogic.noteBest(profile.album[record.sp], record.sk)
	if rose and before ~= nil then
		Analytics.custom(player, "SparkBest", record.sk, { record.sp, SparkLogic.letter(record.sk) })
	end
end

-- Removes one pet by id (support, QA and test cleanup): it leaves its place (R40: following or on
-- show; the slot stays empty) and the collection. A pet in a trade (offered, or given in a set
-- pendingTrade) is refused like every other removal path (trade security audit M3).
function Pets.remove(player: Player, petId: string)
	local profile = PlayerData.get(player)
	if not profile or not profile.pets[petId] then
		return
	end
	if Pets.isTradeLocked(player, petId) then
		warn(`[Pets] remove {petId} of {player.Name} refused: in a trade`)
		return
	end
	local wasFollowing = PlaceLogic.isFollowing(profile, petId)
	local gone = profile.pets[petId]
	PlaceLogic.removePet(profile, petId)
	lost(player, { gone }, "delete")
	if wasFollowing then
		Exhibit.publishFollower(player)
	end
	Sync.petRemoved(player, petId)
	Sync.markDirty(player)
	for _, hook in removedHooks do
		task.spawn(hook, player, petId)
	end
end

-- TRD-02: a committed trade was applied to the loaded profile (Data/TradeJournal.apply, one step
-- without yielding). Tells the owner's client and the hooks: the pets that left (R40: a follower
-- among them republishes the followers) and the received records (Stored; `isNew[uid]` when the
-- species was found for the first time).
function Pets.announceTrade(
	player: Player,
	removed: { string },
	followerLeft: boolean,
	added: { any },
	isNew: { [string]: boolean }
)
	if followerLeft then
		Exhibit.publishFollower(player)
	end
	if #removed > 0 then
		Sync.petsRemoved(player, removed)
		for _, id in removed do
			for _, hook in removedHooks do
				task.spawn(hook, player, id)
			end
		end
	end
	for _, record in added do
		local fresh = isNew[record.id] == true
		if fresh then
			Analytics.custom(player, "NewSpecies", 1, { record.sp })
		end
		announce(player, record, fresh)
	end
	Sync.markDirty(player)
end

-- Pets that are offered in an open trade cannot be evolved, removed or re-locked (Trade sets this).
local tradeLocked: { [Player]: { [string]: boolean } } = {}
-- Rev 60 (R37, R40): whether a follower is in an active huddle (set by Systems/Bonuses).
local huddleCheck: ((Player, string) -> boolean)? = nil

function Pets.setHuddleCheck(fn: (Player, string) -> boolean)
	huddleCheck = fn
end

function Pets.setTradeLocked(player: Player, ids: { string }?)
	if ids then
		local set = {}
		for _, id in ids do
			set[id] = true
		end
		tradeLocked[player] = set
	else
		tradeLocked[player] = nil
	end
	Sync.markDirty(player) -- rev 60: the Pets detail disables the place row of an offered pet
end

-- The gives of a trade whose pendingTrade is set (trade security audit M3). While the live profile's
-- pendingTrade is this id they are locked for every removal path, whatever the open-trade lock above
-- says (QA `tradeLock`, a future remover): only the trade's apply removes them. Systems/Trade sets it
-- before the commit writes pendingTrade and clears it when the trade settles; a reload (new
-- pendingTrade) makes a stale entry inert.
local pendingGives: { [Player]: { id: string, set: { [string]: boolean } } } = {}

function Pets.setPendingGives(player: Player, id: string?, ids: { string }?)
	if id and ids then
		local set = {}
		for _, uid in ids do
			set[uid] = true
		end
		pendingGives[player] = { id = id, set = set }
	else
		pendingGives[player] = nil
	end
	Sync.markDirty(player)
end

local function pendingSet(player: Player): { [string]: boolean }?
	local entry = pendingGives[player]
	if not entry then
		return nil
	end
	local profile = PlayerData.get(player)
	if not profile or profile.pendingTrade ~= entry.id then
		return nil
	end
	return entry.set
end

-- Every trade lock a removal path honours: the open trade's offers and a pending trade's gives.
local function lockedSet(player: Player): { [string]: boolean }?
	local open, pending = tradeLocked[player], pendingSet(player)
	if not pending then
		return open
	elseif not open then
		return pending
	end
	local union = table.clone(open)
	for id in pending do
		union[id] = true
	end
	return union
end

-- The pets in the player's open trade or a pending trade's gives (a copy; empty without a trade).
-- Systems/Bonuses counts them for nothing (R36) and HuddleFollow refuses them ("trade").
function Pets.tradeSet(player: Player): { [string]: boolean }
	local set = lockedSet(player)
	return if set then table.clone(set) else {}
end

-- The pets in the player's trade, for the client (`tradeLocked` in the synced state).
Sync.addProvider(function(player: Player, state: { [string]: any })
	local list = {}
	local set = lockedSet(player)
	if set then
		for id in set do
			table.insert(list, id)
		end
	end
	table.sort(list)
	state.tradeLocked = list
end)

function Pets.isTradeLocked(player: Player, petId: string): boolean
	local set = lockedSet(player)
	return set ~= nil and set[petId] == true
end

-- Evolution (R9, PET-02-AC1). The client names the exact pets ({ uid, uid, uid }: the set its confirm
-- step showed); PetLogic.planEvolve checks the whole request (shape, ownership, locked, bound, in a
-- trade, same species / variant / star, below the top star) and nothing changes when it fails.
-- Accepted, in one step without yielding: the three records go, one new record (new id, star + 1,
-- the largest size, visual only since rev 51) is made with one place (R40: following in the place of
-- an input that followed, else the lowest exhibit slot an input held, else stored), freed slots are
-- refilled, the profile saves once, the client gets one `removeMany`
-- and one `add`. Income is derived from the record (EconomyLogic.petIncome: x2 per star), so the
-- base republish (Exhibit.refresh) recomputes it. Evolution is free: no Wallet call.
-- Returns (ok, reason?, record?).
function Pets.evolve(player: Player, uids: any): (boolean, string?, any?)
	local profile = PlayerData.get(player)
	if not profile then
		return false, "stale", nil
	end
	local plan, reason = PetLogic.planEvolve(profile, uids, lockedSet(player))
	if not plan then
		return false, reason, nil
	end
	-- Build the result before touching the inputs, then swap with no yield and nothing that can
	-- throw in between (discover repairs a malformed album entry instead of erroring).
	local r = plan.result
	-- the best Spark grade of the three (R9, rev 39)
	local roll: Roll = { sp = r.sp, sz = r.sz, va = r.va, stars = r.stars, sk = r.sk }
	local first = profile.pets[plan.ids[1]] -- the chosen pet: the result keeps the zone it was caught in
	local record = newRecord(profile, roll, "evolve", if type(first) == "table" then first.zn else nil)
	-- rev 50: the chosen pet's nickname, else the first other input's (Systems/PetNames shows it)
	local inputs = {}
	for _, id in plan.ids do
		table.insert(inputs, profile.pets[id])
	end
	record.pv = Provenance.origin("evolve", record.at, record.zn, game.JobId, plan.ids)
	record.nk = PetNameLogic.evolvedName(inputs)
	-- R40: the result has one place: following if an input followed (in that input's place in the
	-- follow order), else the lowest exhibit slot an input held, else stored; the other slots the
	-- inputs held are freed and refilled below
	profile.pets[record.id] = record
	local _, freed = PlaceLogic.placeEvolved(profile, plan.ids, record.id)
	for _, id in plan.ids do
		profile.pets[id] = nil
	end
	lost(player, inputs, "evolve")
	local isNew = Pets.discover(profile, roll) -- a new variant key only; the species is owned already
	Pets.noteBest(player, profile, record) -- the result's grade is an input's: the best stays or fills in
	profile.stats.fused = (tonumber(profile.stats.fused) or 0) + 1 -- §5 stats.fused counts evolutions
	if record.stars >= 5 then
		Mastery.evolved(profile, record.sp)
		profile.stats.star5 = (tonumber(profile.stats.star5) or 0) + 1 -- rev 46: 5-star evolutions (titles)
	end
	Sync.petsRemoved(player, plan.ids)
	announce(player, record, isNew) -- one `add` and the granted hooks, after the slot and follower moved
	if #freed > 0 then
		Exhibit.autoFill(player) -- the other inputs' slots are free: refill them like after a catch
	end
	Exhibit.refresh(player) -- base pedestals, income/s and the follower descriptor show the result
	PlayerData.save(player)
	Analytics.custom(player, "EvolveDone", r.stars, { r.sp, r.va })
	Net.event("Notify"):FireClient(player, "petEvolve", { id = record.id, stars = record.stars })
	for _, id in plan.ids do
		for _, hook in removedHooks do
			task.spawn(hook, player, id)
		end
	end
	return true, nil, record
end

-- Bulk release (R7, PET-01-AC3). The request is all or nothing on its shape and ownership (a forged,
-- foreign or repeated uid, more than 100 uids, NaN -> rejected, nothing changes); then only
-- unprotected pets go (locked, exhibited, following and trade-offered pets are kept). The profile
-- changes in one step, saves once and syncs with one op. Release pays nothing (R7: "release gives
-- nothing back"), so no Wallet call. Returns (ok, reason?, plan?).
function Pets.release(player: Player, uids: any): (boolean, string?, PetLogic.Plan?)
	local profile = PlayerData.get(player)
	if not profile then
		return false, "stale", nil
	end
	local plan, reason = PetLogic.planRelease(profile.pets, uids, PetLogic.guards(profile, lockedSet(player)))
	if not plan then
		return false, reason, nil
	end
	local released = {}
	for _, id in plan.ids do
		table.insert(released, profile.pets[id])
		profile.pets[id] = nil
	end
	lost(player, released, "release")
	Sync.petsRemoved(player, plan.ids)
	Sync.markDirty(player)
	PlayerData.save(player)
	Net.event("Notify"):FireClient(player, "petRelease", { released = #plan.ids, kept = plan.kept })
	for _, id in plan.ids do
		for _, hook in removedHooks do
			task.spawn(hook, player, id)
		end
	end
	return true, nil, plan
end

-- Release requests are rarer than lock / follow taps and each one saves: 1 per 2 s, burst 2.
Pets.RELEASE_RATE = 0.5
Pets.RELEASE_BURST = 2

-- Each accepted evolution saves too; a player evolving a batch taps about once a second: 1 per 2 s,
-- burst 3 (with release, at most about one profile write per second per player).
Pets.EVOLVE_RATE = 0.5
Pets.EVOLVE_BURST = 3

-- PetFollow (rev 60, R40): Guard drops floods above the remote's contract rate (Net/Contracts) quietly;
-- accepted calls reach the checks at FOLLOW_RATE with FOLLOW_BURST ("cooldown" beyond, logged), like
-- PetRename.
Pets.FOLLOW_REMOTE = "PetFollow"
Pets.FOLLOW_REMOTE_RATE = Contracts.get("PetFollow").rate
Pets.FOLLOW_REMOTE_BURST = Contracts.get("PetFollow").burst
Pets.FOLLOW_RATE = 2
Pets.FOLLOW_BURST = 4
Pets.FOLLOW_SPECS = Contracts.get("PetFollow").args

-- The last PetFollow refusals of each player, oldest first (QA, engine tests; init.server.luau feeds
-- it from Guard.onReject, so the quiet "args" and "rate" refusals are in it too).
Pets.FOLLOW_LOG = 20
local followRejects: { [Player]: { string } } = {}

-- `count`: how many refusals one call stands for (Guard aggregates rate drops, audit A9); at most
-- FOLLOW_LOG entries are added.
function Pets.noteFollowReject(player: Player, reason: string, count: number?)
	if not player:IsDescendantOf(Players) then
		return -- processed after the player left: never re-create the entry
	end
	local list = followRejects[player] or {}
	followRejects[player] = list
	for _ = 1, math.clamp(count or 1, 1, Pets.FOLLOW_LOG) do
		table.insert(list, reason)
	end
	while #list > Pets.FOLLOW_LOG do
		table.remove(list, 1)
	end
end

function Pets.followRejections(player: Player): { string }
	return table.clone(followRejects[player] or {})
end

Players.PlayerRemoving:Connect(function(player: Player)
	followRejects[player] = nil
	pendingGives[player] = nil
end)

-- Follow / Store (`PetFollow(uid, on)`, rev 60, R40). The server checks, before changing anything:
-- the profile is loaded ("stale"), the uid is a pet of this player ("owned"), it is not offered in a
-- trade ("trade"). on = true: a follower is a no-op; a pet on show leaves its slot (which stays
-- empty); with every follow slot taken the longest-following follower is stored ("slots" when none
-- can be). on = false: the pet is stored (a pet that does not follow is a no-op). Accepted changes
-- mark the profile dirty (no forced save) and republish the followers and the base. Returns
-- (ok, reason?).
-- Rev 126 (quick follow, the Pets panel's swap mode): `replace`, only with on = true, is the follower
-- the player picked to make room: one request swaps them (PlaceLogic.swap: `uid` takes its place in
-- the follow order, `replace` is stored). It must be another uid ("args"), follow now ("swap") and not
-- be offered in a trade ("trade"); a refusal changes nothing.
function Pets.follow(player: Player, uid: any, on: any, replace: any): (boolean, string?)
	local profile = PlayerData.get(player)
	if not profile then
		return false, "stale"
	end
	if not PetLogic.isUid(uid) or type(on) ~= "boolean" then
		return false, "args"
	end
	if replace ~= nil and (not on or not PetLogic.isUid(replace) or replace == uid) then
		return false, "args"
	end
	if not RateLimit.allow(player, "PetFollowAccept", Pets.FOLLOW_RATE, Pets.FOLLOW_BURST) then
		return false, "cooldown"
	end
	if type(profile.pets[uid]) ~= "table" then
		return false, "owned"
	end
	if Pets.isTradeLocked(player, uid) then
		return false, "trade"
	end
	local changed = false
	if on and replace ~= nil then
		local ok, reason, moved = PlaceLogic.swap(profile, uid, replace, lockedSet(player))
		if not ok then
			return false, reason
		end
		changed = moved.changed
	elseif on then
		-- R40: every slot taken replaces the longest-following follower outside an active huddle (R37)
		local inHuddle = if huddleCheck
			then function(id: string): boolean
				return (huddleCheck :: (Player, string) -> boolean)(player, id)
			end
			else nil
		local ok, reason, moved = PlaceLogic.follow(profile, uid, lockedSet(player), inHuddle)
		if not ok then
			return false, reason
		end
		changed = moved.changed
	else
		changed = PlaceLogic.unfollow(profile, uid)
	end
	if changed then
		Sync.markDirty(player)
		Exhibit.refresh(player) -- the followers' descriptors and names, the base, income/s
	end
	return true
end

local ACTIONS = { lock = true, evolve = true, release = true }

-- PetAction(action, a, b): "lock" (uid, locked); "evolve" ({ uid x3 }); "release" ({ uid }). GAME_SPEC
-- §4 lists these as PetLock / PetEvolve / PetRelease; they share one remote (CORE-03 contract),
-- validated per action here. Rev 60: following moved to its own remote, `PetFollow` (Pets.follow).
function Pets.handleAction(player: Player, action: any, petId: any, value: any): (boolean, string?)
	if not Validate.isOneOf(action, ACTIONS) then
		return false, "args"
	end
	local profile = PlayerData.get(player)
	if not profile then
		return false, "stale"
	end
	if action == "release" then
		if value ~= nil then
			return false, "args"
		end
		local paused = KillSwitch.refusal("release")
		if paused then
			return false, paused
		end
		if not RateLimit.allow(player, "PetRelease", Pets.RELEASE_RATE, Pets.RELEASE_BURST) then
			return false, "cooldown"
		end
		local ok, reason = Pets.release(player, petId)
		return ok, reason
	elseif action == "evolve" then
		if value ~= nil then
			return false, "args"
		end
		local paused = KillSwitch.refusal("evolve")
		if paused then
			return false, paused
		end
		if not RateLimit.allow(player, "PetEvolve", Pets.EVOLVE_RATE, Pets.EVOLVE_BURST) then
			return false, "cooldown"
		end
		local ok, reason = Pets.evolve(player, petId)
		return ok, reason
	elseif action == "lock" then
		local ok, reason = PetLogic.checkLock(profile.pets, petId, value, lockedSet(player))
		if not ok then
			return false, reason
		end
		local rec = profile.pets[petId]
		rec.lk = value
		Sync.petUpdated(player, rec)
		return true
	end
	return false, "args"
end

return Pets
