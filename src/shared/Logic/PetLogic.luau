--!strict
-- Pure pet rules (GAME_SPEC §4 Pets, R7, R9, R10, R40): argument checks for lock / release,
-- the release plan and the evolution plan, the pet's world size and the follower's motion. Shared so
-- the server decides with the same rules the Collection panel uses to grey out cards and to propose
-- the three pets of an evolution. No state and no instances, except `speciesLongest`, which measures
-- a species' model once (lazy PetBuilder, cached) for the world size.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Freeze = require(script.Parent.FreezeLogic)
local PetsConfig = require(ReplicatedStorage.Shared.Config.Pets)
local Rarities = require(ReplicatedStorage.Shared.Config.Rarities)
local Economy = require(ReplicatedStorage.Shared.Config.Economy)
local EconomyData = require(ReplicatedStorage.Shared.Config.EconomyData) :: any
local EconomyLogic = require(ReplicatedStorage.Shared.Logic.EconomyLogic)
local SparkLogic = require(ReplicatedStorage.Shared.Logic.SparkLogic)
local SparkDisplay = require(ReplicatedStorage.Shared.Config.SparkDisplay)

local PetLogic = {}

PetLogic.MAX_RELEASE = 100 -- uids per PetRelease request (§4 Pets)
PetLogic.UID_MAX = 64 -- GUIDs are 36 characters; anything longer is forged
PetLogic.CONFIRM_TIER = 4 -- Epic and above get an extra warning in the confirm step (R7)
PetLogic.EVOLVE_INPUTS = EconomyData.evolution.inputs :: number -- pets per evolution (R9: 3)
PetLogic.MAX_STAR = Economy.MAX_STAR -- ★5 is the top (R9)
assert(
	type(PetLogic.EVOLVE_INPUTS) == "number"
		and PetLogic.EVOLVE_INPUTS >= 2
		and PetLogic.EVOLVE_INPUTS == math.floor(PetLogic.EVOLVE_INPUTS),
	"EconomyData.evolution.inputs must be a whole number >= 2"
)

-- Why a pet cannot be released: locked (R10), on the exhibit, following (R40) or offered in a trade.
export type Block = "locked" | "exhibit" | "follower" | "trade"

export type Guards = {
	hold: boolean?,
	exhibit: { [string]: boolean },
	followers: { [string]: boolean }, -- rev 60 (R40): every pet that follows
	trade: { [string]: boolean }?,
}

export type Plan = {
	ids: { string }, -- pets that will be removed, in request order
	kept: number, -- requested pets that stay (protected)
	keptBy: { [string]: number }, -- Block -> count
}

function PetLogic.isUid(value: any): boolean
	return type(value) == "string" and #value > 0 and #value <= PetLogic.UID_MAX
end

-- Protection sets from a profile (exhibit references by value) and the open trade's pet set.
function PetLogic.guards(profile: any, trade: { [string]: boolean }?): Guards
	local exhibit: { [string]: boolean } = {}
	if type(profile.exhibit) == "table" then
		for _, id in profile.exhibit do
			if type(id) == "string" then
				exhibit[id] = true
			end
		end
	end
	local followers: { [string]: boolean } = {}
	if type(profile.followers) == "table" then
		for _, id in profile.followers do
			if type(id) == "string" then
				followers[id] = true
			end
		end
	end
	return { exhibit = exhibit, followers = followers, trade = trade, hold = Freeze.held(profile, os.time()) }
end

function PetLogic.releaseBlock(record: any, id: string, guards: Guards): Block?
	if guards.hold then
		return "locked"
	end
	if record.lk == true or record.fz then
		return "locked"
	elseif guards.exhibit[id] then
		return "exhibit"
	elseif guards.followers[id] then
		return "follower"
	elseif guards.trade and guards.trade[id] then
		return "trade"
	end
	return nil
end

-- A client-sent uid list: a plain array of 1..MAX_RELEASE distinct uid strings. Anything else
-- ("args", "too many", "duplicate") rejects the whole request.
function PetLogic.parseUids(value: any): ({ string }?, string?)
	if type(value) ~= "table" then
		return nil, "args"
	end
	local n, maxKey = 0, 0
	local seen: { [string]: boolean } = {}
	for k, v in value do
		n += 1
		if n > PetLogic.MAX_RELEASE then
			return nil, "too many"
		end
		if type(k) ~= "number" or k ~= math.floor(k) or k < 1 or k > PetLogic.MAX_RELEASE then
			return nil, "args"
		end
		if not PetLogic.isUid(v) then
			return nil, "args"
		end
		if seen[v] then
			return nil, "duplicate"
		end
		seen[v] = true
		maxKey = math.max(maxKey, k)
	end
	if n == 0 or maxKey ~= n then
		return nil, "args"
	end
	local ids = table.create(n)
	for i = 1, n do
		ids[i] = value[i]
	end
	return ids, nil
end

-- Bulk release (R7, PET-01-AC3): all or nothing on the request itself (shape, count, every uid
-- owned), then only unprotected pets are planned for removal; protected ones are kept and counted.
-- Nothing removable -> "nothing to release" so a repeated request changes nothing and saves nothing.
function PetLogic.planRelease(pets: { [string]: any }, value: any, guards: Guards): (Plan?, string?)
	local ids, reason = PetLogic.parseUids(value)
	if not ids then
		return nil, reason
	end
	for _, id in ids do
		if type(pets[id]) ~= "table" then
			return nil, "not owned"
		end
	end
	local plan: Plan = { ids = {}, kept = 0, keptBy = {} }
	for _, id in ids do
		local block = PetLogic.releaseBlock(pets[id], id, guards)
		if block then
			plan.kept += 1
			plan.keptBy[block] = (plan.keptBy[block] or 0) + 1
		else
			table.insert(plan.ids, id)
		end
	end
	if #plan.ids == 0 then
		return nil, "nothing to release"
	end
	return plan, nil
end

-- PetLock(uid, locked) (R10, PET-01-AC2).
function PetLogic.checkLock(
	pets: { [string]: any },
	uid: any,
	locked: any,
	trade: { [string]: boolean }?
): (boolean, string?)
	if not PetLogic.isUid(uid) or type(locked) ~= "boolean" then
		return false, "args"
	end
	if type(pets[uid]) ~= "table" then
		return false, "not owned"
	end
	if trade and trade[uid] then
		return false, "in trade"
	end
	return true, nil
end

-- Rarity tier of a pet record (1 Common .. 9 Divine); unknown species count as tier 1.
function PetLogic.tier(record: any): number
	local sp = PetsConfig.byId[record.sp]
	local rarity = sp and Rarities.byId[sp.rarity]
	return if rarity then rarity.tier else 1
end

-- How many of the given pets are Epic or above (the confirm step warns about them).
function PetLogic.preciousCount(pets: { [string]: any }, ids: { string }): number
	local n = 0
	for _, id in ids do
		local rec = pets[id]
		if rec and PetLogic.tier(rec) >= PetLogic.CONFIRM_TIER then
			n += 1
		end
	end
	return n
end

local function finite(n: number): boolean
	return n == n and n ~= math.huge and n ~= -math.huge
end

-- The confirm step's warnings (R7, QLT-02): how many of the given pets are Epic or above, how many
-- are Spark S or S+, and how many are either (one pet counts once).
function PetLogic.warnCounts(pets: { [string]: any }, ids: { string }): (number, number, number)
	local epic, spark, either = 0, 0, 0
	for _, id in ids do
		local rec = pets[id]
		if rec then
			local e = PetLogic.tier(rec) >= PetLogic.CONFIRM_TIER
			local s = SparkLogic.isGrade(rec.sk) and rec.sk >= SparkDisplay.WARN_FROM
			epic += if e then 1 else 0
			spark += if s then 1 else 0
			either += if e or s then 1 else 0
		end
	end
	return epic, spark, either
end

-- Keep best (R26, R7, QLT-02-AC3). Per species and variant (all owned pets of it, ranked by income,
-- with stars and Spark for fairies, ties by id) the `keep` best stay; the rest may be selected: never
-- locked, exhibited, following or in a trade (`guards`), never above rarity tier `upTo`, and never
-- Spark S or S+ unless `top`. Only pets in `within` (the shown cards; nil: all) are selected. The
-- result is sorted lowest income first (so a capped request releases the weakest); the server
-- re-checks every uid under PetRelease rules (planRelease) when it is sent.
export type KeepOptions = { keep: number, upTo: number, top: boolean }

function PetLogic.keepBest(
	pets: { [string]: any },
	guards: Guards,
	opts: KeepOptions,
	incomeOf: (any) -> number,
	within: { [string]: boolean }?
): { string }
	local keep = if type(opts.keep) == "number" and opts.keep == opts.keep
		then math.max(0, math.floor(opts.keep))
		else 0
	local income: { [string]: number } = {}
	local fairyQuality: { [string]: number } = {}
	local groups: { [string]: { string } } = {}
	for id, rec in pets do
		if type(rec) ~= "table" then
			continue
		end
		local v = incomeOf(rec)
		income[id] = if type(v) == "number" and finite(v) then v else 0
		if type(rec.sp) == "string" and not EconomyLogic.earnsPetIncome(rec.sp) then
			local stars = if type(rec.stars) == "number" and finite(rec.stars) then rec.stars else 1
			fairyQuality[id] = Economy.STAR_INCOME ^ (math.clamp(stars, 1, PetLogic.MAX_STAR) - 1)
				* SparkLogic.factor(rec.sk)
		end
		local key = `{tostring(rec.sp)}|{tostring(rec.va)}`
		local group = groups[key]
		if not group then
			group = {}
			groups[key] = group
		end
		table.insert(group, id)
	end
	local function stronger(a: string, b: string): boolean
		if income[a] ~= income[b] then
			return income[a] > income[b]
		end
		local qualityA, qualityB = fairyQuality[a] or 0, fairyQuality[b] or 0
		if qualityA ~= qualityB then
			return qualityA > qualityB
		end
		return a < b
	end
	local out: { string } = {}
	for _, group in groups do
		table.sort(group, stronger)
		for rank = keep + 1, #group do
			local id = group[rank]
			local rec = pets[id]
			if within and not within[id] then
				continue
			end
			if PetLogic.releaseBlock(rec, id, guards) then
				continue
			end
			if PetLogic.tier(rec) > opts.upTo then
				continue
			end
			if not opts.top and SparkLogic.isGrade(rec.sk) and rec.sk >= SparkDisplay.WARN_FROM then
				continue
			end
			table.insert(out, id)
		end
	end
	table.sort(out, function(a, b)
		if income[a] ~= income[b] then
			return income[a] < income[b]
		end
		local qualityA, qualityB = fairyQuality[a] or 0, fairyQuality[b] or 0
		if qualityA ~= qualityB then
			return qualityA < qualityB
		end
		return a < b
	end)
	return out
end

-- World size (owner 2026-12-04: a tamed pet keeps the size it had as a runner; spec rev 38, owner
-- 2026-12-04: "give each species a base size class according to what animal it is, and normalise
-- every pet to it"). Ice uses iceScale, runners and menus use worldScale, the PetBuilder `scale`
-- option: the rolled size `sz` times a per-species normaliser that brings a size-1 pet's larger
-- dimension (its longest horizontal side or its height at PetBuilder scale 1, recipe scale included)
-- to its size class's target (Config/Pets SIZE_CLASSES: tiny 1.6, small 2.4, medium 3.4, large 4.6,
-- huge 6.0 studs). WORLD_SCALE applies to models after gameplay sizing. Spec rev 65 and rev 67
-- ("a huge pet should shrink only while moving"): a follower whose owner moves uses followScale, the
-- same rule with the class target capped at Pets.FOLLOW_CLASS's (large, 4.6), so a huge pet moves at
-- the size a large pet of its rolled size has. Standing followers regain full size.
PetLogic.WORLD_SCALE = 1.5

-- The scale for a pet whose longest horizontal extent at PetBuilder scale 1 is `longest` and whose
-- height is `tallest`, normalised so the larger of the two is `target` studs at size 1 (pure). With no
-- usable extent or target the normaliser is 1.
function PetLogic.displayScale(sz: any, longest: number?, tallest: number?, target: number?): number
	local size = if type(sz) == "number" and sz == sz then math.clamp(sz, 0.5, 3) else 1
	local l = if longest and finite(longest) and longest > 0 then longest else 0
	local h = if tallest and finite(tallest) and tallest > 0 then tallest else 0
	local big = math.max(l, h)
	local norm = if target and finite(target) and target > 0 and big > 0 then target / big else 1
	return size * norm
end

-- Target studs of a species' size class at size 1; nil for an unknown species.
function PetLogic.classTarget(speciesId: string): number?
	local sp = PetsConfig.byId[speciesId]
	local c = if sp then PetsConfig.sizeClassById[sp.sizeClass] else nil
	return if c then c.target else nil
end

local longestOf: { [string]: number } = {}
local tallestOf: { [string]: number } = {}
local footprintOf: { [string]: { number } } = {} -- width, length

-- Longest horizontal extent (max of PetBuilder's Width and Length) of a species at scale 1, measured
-- once per species by building and destroying its model (PetBuilder is required lazily; since spec
-- rev 48 the server measures too: IceLogic.blockFor sizes a block to hold its pet). nil for an unknown
-- species.
function PetLogic.speciesLongest(speciesId: string): number?
	local known = longestOf[speciesId]
	if known then
		return known
	end
	if not PetsConfig.byId[speciesId] then
		return nil
	end
	local PetBuilder = require(script.Parent.Parent.PetBuilder)
	local ok, model = pcall(PetBuilder.build, speciesId, "normal", { sparkle = false })
	if not ok then
		return nil
	end
	local w, l, h = model:GetAttribute("Width"), model:GetAttribute("Length"), model:GetAttribute("Height")
	model:Destroy()
	if type(w) ~= "number" or type(l) ~= "number" then
		return nil
	end
	local longest = math.max(w, l)
	longestOf[speciesId] = longest
	footprintOf[speciesId] = { w, l }
	if type(h) == "number" then
		tallestOf[speciesId] = h
	end
	return longest
end

-- Height of a species at scale 1 (measured with speciesLongest); nil when unknown.
function PetLogic.speciesTallest(speciesId: string): number?
	if PetLogic.speciesLongest(speciesId) == nil then
		return nil
	end
	return tallestOf[speciesId]
end

-- Footprint of a species at scale 1: PetBuilder's Width (X) and Length (Z) round its bottom-centre
-- pivot (measured with speciesLongest; the exhibit's pedestal fit keeps it on the top); nil when unknown.
function PetLogic.speciesFootprint(speciesId: string): (number?, number?)
	if PetLogic.speciesLongest(speciesId) == nil then
		return nil, nil
	end
	local f = footprintOf[speciesId]
	if not f then
		return nil, nil
	end
	return f[1], f[2]
end

-- Keep class thresholds and specimen rolls independent of the visual multiplier.
local function modelScale(speciesId: string, sz: any, target: number?): number
	if not target then
		return PetLogic.displayScale(sz, nil, nil)
	end
	return PetLogic.WORLD_SCALE
		* PetLogic.displayScale(sz, PetLogic.speciesLongest(speciesId), PetLogic.speciesTallest(speciesId), target)
end

-- Keep the shell and its contents at their original dimensions for spawn clearance.
function PetLogic.iceScale(speciesId: string?, sz: any): number
	local id = speciesId or ""
	return modelScale(id, sz, PetLogic.classTarget(id))
end

-- Only the selected Celestial guardians join the two highest tiers at giant size.
local celestialGuardians: { [string]: boolean } = {
	caldera_titan = true,
	ember_cerberus = true,
	abyss_lantern = true,
	solar_phoenix = true,
	star_mammoth = true,
	star_koi_dragon = true,
}

function PetLogic.isGiant(speciesId: string): boolean
	local sp = PetsConfig.byId[speciesId]
	return sp ~= nil and (sp.rarity == "divine" or sp.rarity == "transcendent" or celestialGuardians[speciesId] == true)
end

-- Longest dimension in studs. Giants taper above roll 1 so the largest
-- specimens still fit a formation (25.2, 23.6 and 23.4 at 2.6).
-- Inventory sorting uses this same calculation without constructing a model.
function PetLogic.worldExtent(speciesId: string, sz: any): number
	local sp = PetsConfig.byId[speciesId]
	local roll = PetLogic.displayScale(sz, nil, nil)
	if sp and sp.rarity == "divine" then
		return 18 * math.min(roll, 1) + 4.5 * math.max(roll - 1, 0)
	elseif sp and sp.rarity == "transcendent" then
		return 14 * math.min(roll, 1) + 6 * math.max(roll - 1, 0)
	elseif celestialGuardians[speciesId] then
		-- Meet the frozen Huge extent at the maximum roll without shrinking on thaw.
		return 12 * math.min(roll, 1) + 7.125 * math.max(roll - 1, 0)
	end
	return (PetLogic.classTarget(speciesId) or 0) * PetLogic.WORLD_SCALE * roll
end

function PetLogic.worldScale(speciesId: string?, sz: any): number
	local id = speciesId or ""
	if not PetLogic.isGiant(id) then
		return PetLogic.iceScale(id, sz)
	end
	return PetLogic.displayScale(
		1,
		PetLogic.speciesLongest(id),
		PetLogic.speciesTallest(id),
		PetLogic.worldExtent(id, sz)
	)
end

-- The class target a following pet is drawn at while its owner moves (rev 65, 67): its own, at most
-- Pets.FOLLOW_CLASS's. Unknown species have no target.
function PetLogic.followClassTarget(speciesId: string): number?
	local own = PetLogic.classTarget(speciesId)
	local cap = PetsConfig.sizeClassById[PetsConfig.FOLLOW_CLASS].target
	return if own then math.min(own, cap) else nil
end

-- The PetBuilder scale of a following pet while its owner moves (rev 65, 67): worldScale with
-- followClassTarget, so never bigger
-- than worldScale, including when a rare pet has a smaller gameplay class.
function PetLogic.followScale(speciesId: string?, sz: any): number
	local id = speciesId or ""
	return modelScale(id, sz, PetLogic.followClassTarget(id))
end

local boxOf: { [string]: Vector3 } = {}

-- A species' box at PetBuilder scale 1 as (length, height, width) in studs, measured once per species
-- (like speciesLongest; the server's ice blocks read it too, spec rev 48). nil when unknown.
function PetLogic.speciesBox(speciesId: string): Vector3?
	local known = boxOf[speciesId]
	if known then
		return known
	end
	if not PetsConfig.byId[speciesId] then
		return nil
	end
	local PetBuilder = require(script.Parent.Parent.PetBuilder)
	local ok, model = pcall(PetBuilder.build, speciesId, "normal", { sparkle = false })
	if not ok then
		return nil
	end
	local w, l, h = model:GetAttribute("Width"), model:GetAttribute("Length"), model:GetAttribute("Height")
	model:Destroy()
	if type(w) ~= "number" or type(l) ~= "number" or type(h) ~= "number" then
		return nil
	end
	local box = Vector3.new(l, h, w)
	boxOf[speciesId] = box
	return box
end

function PetLogic.iceBox(speciesId: string, sz: any): Vector3?
	local box = PetLogic.speciesBox(speciesId)
	return if box then box * PetLogic.iceScale(speciesId, sz) else nil
end

-- The pet's box at its world size (runner or resting follower) as
-- (length, height, width) in studs; nil for an unknown species.
function PetLogic.worldBox(speciesId: string, sz: any): Vector3?
	local box = PetLogic.speciesBox(speciesId)
	if not box then
		return nil
	end
	return box * PetLogic.worldScale(speciesId, sz)
end

-- The box of a following pet while its owner moves (followScale, rev 65, 67) as (length, height, width);
-- nil when unknown.
function PetLogic.followBox(speciesId: string, sz: any): Vector3?
	local box = PetLogic.speciesBox(speciesId)
	if not box then
		return nil
	end
	return box * PetLogic.followScale(speciesId, sz)
end

-- Follower motion (PET-01-AC1, rev 18: within 6 studs of the owner's root, measured to the pet's
-- nearest edge, on every client). Each client draws the follower and moves it with these rules
-- (owner feedback 2026-12-04: it must not swing round with the owner's turns):
--   * The slot (right and behind) is laid out along the owner's WALKING direction (smoothed velocity),
--     never the owner's facing, so turning in place moves nothing.
--   * While the owner walks, the pet trails to that slot with exponential smoothing.
--   * While the owner stands, the pet stays wherever it is inside a comfortable band around the owner;
--     only when it is too close or too far does it walk back to the middle of the band.
--   * It turns smoothly (exponential yaw damping): towards where it walks while moving, slowly towards
--     the owner's walking direction while standing.
--   * Bigger pets keep their size and keep further out: band, slot and leash grow with the footprint.
--   * Hard guards: a horizontal leash, a 3D leash on the drawn point (`leash`), a snap to the slot
--     after a teleport or respawn, and NaN-safe input.
PetLogic.FOLLOW_OFFSET = Vector3.new(2.6, 0, 2.4) -- walking space: right and behind (+Z is behind)
PetLogic.FOLLOW_NEAR = 1.8 -- comfortable band around a standing owner (a point-sized pet) ...
PetLogic.FOLLOW_FAR = 3.6 -- ... the pet walks only when it is outside it
PetLogic.FOLLOW_LEASH = 4.5 -- max horizontal distance from the owner to the pet's nearest edge
PetLogic.FOLLOW_MAX = 5.8 -- max 3D distance from the owner's root to that edge (AC1 bound is 6)
PetLogic.FOLLOW_SHARPNESS = 8 -- 1/s; higher follows tighter
PetLogic.FOLLOW_SNAP = 40 -- farther than this from the slot (respawn, server move): jump to it
PetLogic.FOLLOW_WALK = 3 -- owner horizontal speed (studs/s) that counts as walking (a spin in place reads ~0)
PetLogic.FOLLOW_HEADING_RATE = 6 -- 1/s: how fast the walking direction (and so the slot) turns
PetLogic.FOLLOW_CATCHUP = 10 -- studs/s the pet may run faster than its walking owner
PetLogic.FOLLOW_SETTLE_SPEED = 7 -- studs/s when it walks back into the band
PetLogic.FOLLOW_TURN_RATE = 10 -- 1/s facing damping while it moves
PetLogic.FOLLOW_IDLE_TURN_RATE = 1.5 -- 1/s facing settle while it stands
-- The owner's body for the slot (rev 38: huge pets): half its width across the arms (X) and half its
-- depth (Z), and the gap a long pet keeps from it at the slot.
PetLogic.FOLLOW_OWNER = Vector3.new(2, 0, 0.5)
PetLogic.FOLLOW_SIDE_GAP = 0.3

export type FollowShape = {
	near: number, -- comfortable band (horizontal distance from the owner to the pet's centre)
	far: number,
	rest: number, -- where a pet that left the band walks back to
	slot: Vector3, -- walking space: X right, Z behind
	reach: number, -- half the footprint's smaller side: the nearest edge is at least this much
	-- closer to the owner than the centre, whatever the pet's facing
	leash: number, -- max horizontal distance from the owner to the pet's centre
	sharp: number?, -- 1/s: how tightly it trails its slot (FollowFormation lag; nil: FOLLOW_SHARPNESS)
}

export type Follow = {
	pos: Vector3, -- ground point under the pet; Y is the owner's (the client sets the ground height)
	yaw: number, -- facing: CFrame.Angles(0, yaw, 0)
	heading: Vector3, -- the owner's smoothed walking direction (unit, horizontal)
	settling: boolean, -- the owner stands and the pet walks back into its band
	speed: number, -- horizontal speed of the last step (studs/s); drives the hop
}

local FORWARD = Vector3.new(0, 0, -1)
local TAU = 2 * math.pi

-- `v` flattened to the ground and normalised; `fallback` when it has no usable direction.
local function flatUnit(v: Vector3, fallback: Vector3): Vector3
	local f = Vector3.new(v.X, 0, v.Z)
	local m = f.Magnitude
	if m > 1e-4 and finite(m) then
		return f / m
	end
	return fallback
end

-- Yaw of a direction in the CFrame.Angles(0, yaw, 0) convention (LookVector = (-sin, 0, -cos)).
function PetLogic.yawOf(v: Vector3): number
	local f = flatUnit(v, FORWARD)
	return math.atan2(-f.X, -f.Z)
end

-- Exponential yaw damping along the shorter way round; result in [-pi, pi).
function PetLogic.dampYaw(current: number, target: number, rate: number, dt: number): number
	if not finite(target) then
		return if finite(current) then current else 0
	end
	if not finite(current) then
		return target
	end
	local k = if finite(dt) and dt > 0 then 1 - math.exp(-rate * math.min(dt, 0.5)) else 0
	local diff = (target - current + math.pi) % TAU - math.pi
	return (current + diff * k + math.pi) % TAU - math.pi
end

-- Kilncoil can span almost the whole crossing. Rear up before the nose reaches the lip,
-- then follow the drawn climb/descent and keep the vanes up until the landing run clears it.
-- A little lift keeps the low end off the floor (the heavy head needs more than the curled tail).
function PetLogic.coilBank(
	pitch: number,
	state: string,
	since: number,
	dy: number,
	dt: number,
	length: number
): (number, number)
	local slope = 0
	if state == "flyTell" or (state == "fly" and since < 0.2) then
		slope = 1
	elseif state == "fly" and dt > 0 then
		slope = math.clamp(dy / (12 * dt), -1, 1)
	elseif state == "land" then
		slope = -1
	elseif math.abs(pitch) < 0.0001 then
		return 0, 0
	end
	pitch += (math.rad(36) * slope - pitch) * (1 - math.exp(-14 * dt))
	return pitch, length * math.abs(math.sin(pitch)) * (if pitch > 0 then 0.085 else 0.28)
end

-- Use the actual step after formation blending, leash and separation.
-- Dampen from the start of this tick, so a correction never turns twice.
function PetLogic.travelYaw(previous: Follow, current: Follow, position: Vector3, dt: number): number
	local step = position - previous.pos
	local distance = Vector3.new(step.X, 0, step.Z).Magnitude
	if dt > 0 and distance > dt * 0.5 and distance <= PetLogic.FOLLOW_SNAP and current.speed > 0 then
		return PetLogic.dampYaw(previous.yaw, PetLogic.yawOf(step), PetLogic.FOLLOW_TURN_RATE, dt)
	end
	return current.yaw
end

-- Band, slot and leash for a follower whose footprint is `width` (X) by `length` (Z) studs at its
-- world size; nil gives a point-sized pet (the defaults). The band keeps the pet's farthest edge off
-- the owner; the leash lets its centre go `reach` further out, so its nearest edge still stays within
-- FOLLOW_LEASH horizontally and FOLLOW_MAX in 3D (`leash`). A pet long enough to reach up beside its
-- owner at the slot (half its length past the slot's distance behind, minus the owner's half depth)
-- stands its side FOLLOW_SIDE_GAP clear of the owner's arms (rev 38: large and huge pets at big
-- sizes brushed through the owner's arm).
function PetLogic.followShape(width: number?, length: number?): FollowShape
	local w = if width and finite(width) and width > 0 then width else 0
	local l = if length and finite(length) and length > 0 then length else 0
	local reach = math.min(w, l) / 2
	local body = math.max(w, l) / 2
	local leash = PetLogic.FOLLOW_LEASH + reach
	local farMax = leash - 0.3
	local far = math.min(math.max(PetLogic.FOLLOW_FAR, body + 1 + 1.8), farMax)
	local near = math.clamp(body + 1, PetLogic.FOLLOW_NEAR, far - 1)
	local side = math.max(PetLogic.FOLLOW_OFFSET.X, w / 2 + 1)
	if l / 2 > PetLogic.FOLLOW_OFFSET.Z - PetLogic.FOLLOW_OWNER.Z then
		side = math.max(side, w / 2 + PetLogic.FOLLOW_OWNER.X + PetLogic.FOLLOW_SIDE_GAP)
	end
	local slot = Vector3.new(side, 0, PetLogic.FOLLOW_OFFSET.Z)
	local hi = far - 0.05
	if slot.Magnitude > hi then
		-- too far out (a wide pet): come in from behind first, so its side stays clear of the owner
		local x = math.min(side, hi * 0.99)
		local z = math.sqrt(hi * hi - x * x)
		-- A broad pet can run out of leash beside the arms. Slide round the
		-- same arc until the front of the pet clears the owner's back.
		local behind = l / 2 + PetLogic.FOLLOW_OWNER.Z + PetLogic.FOLLOW_SIDE_GAP
		if x < w / 2 + PetLogic.FOLLOW_OWNER.X and z < behind and behind <= hi then
			z = behind
			x = math.sqrt(hi * hi - z * z)
		end
		slot = Vector3.new(x, 0, z)
	else
		slot = slot.Unit * math.max(slot.Magnitude, near)
	end
	return { near = near, far = far, rest = (near + far) / 2, slot = slot, reach = reach, leash = leash }
end

local DEFAULT_SHAPE = PetLogic.followShape(nil, nil)

-- The slot beside and behind an owner at `ownerPos` walking along `heading`.
function PetLogic.followTarget(ownerPos: Vector3, heading: Vector3, shape: FollowShape?): Vector3
	local slot = (shape or DEFAULT_SHAPE).slot
	local h = flatUnit(heading, FORWARD)
	local right = Vector3.new(-h.Z, 0, h.X)
	return ownerPos + right * slot.X - h * slot.Z
end

-- A follower that appears at its slot, facing like its owner (`facing`: the owner's LookVector).
function PetLogic.followNew(ownerPos: Vector3, facing: Vector3, shape: FollowShape?): Follow
	local h = flatUnit(facing, FORWARD)
	return {
		pos = PetLogic.followTarget(ownerPos, h, shape),
		yaw = PetLogic.yawOf(h),
		heading = h,
		settling = false,
		speed = 0,
	}
end

-- One frame. `ownerVel`: the owner's velocity (only its horizontal part is used); `dt` in seconds.
function PetLogic.followStep(f: Follow, ownerPos: Vector3, ownerVel: Vector3, dt: number, shape: FollowShape?): Follow
	local sh = shape or DEFAULT_SHAPE
	dt = if dt == dt then math.clamp(dt, 0, 0.5) else 0
	local vel = Vector3.new(ownerVel.X, 0, ownerVel.Z)
	local speed = vel.Magnitude
	if not finite(speed) then
		speed = 0
	end
	local walking = speed > PetLogic.FOLLOW_WALK
	local heading = flatUnit(f.heading, FORWARD)
	if walking then
		local dir = vel / speed
		heading = flatUnit(heading:Lerp(dir, 1 - math.exp(-PetLogic.FOLLOW_HEADING_RATE * dt)), dir)
	end
	local target = PetLogic.followTarget(ownerPos, heading, sh)
	local cur = Vector3.new(f.pos.X, target.Y, f.pos.Z)
	local away = Vector3.new(cur.X - target.X, 0, cur.Z - target.Z)
	if not (away.Magnitude <= PetLogic.FOLLOW_SNAP) then -- also catches NaN
		return { pos = target, yaw = PetLogic.yawOf(heading), heading = heading, settling = false, speed = 0 }
	end

	local rel = Vector3.new(cur.X - ownerPos.X, 0, cur.Z - ownerPos.Z)
	local dist = rel.Magnitude
	local settling = f.settling
	local goal: Vector3? = nil
	local cap = PetLogic.FOLLOW_SETTLE_SPEED
	if walking then
		settling = false
		goal = target
		cap = speed + PetLogic.FOLLOW_CATCHUP
	else
		if dist < sh.near or dist > sh.far then
			settling = true
		end
		if settling then
			local dir = if dist > 1e-3 then rel / dist else flatUnit(target - ownerPos, -heading)
			goal = Vector3.new(ownerPos.X + dir.X * sh.rest, target.Y, ownerPos.Z + dir.Z * sh.rest)
		end
	end
	local pos = cur
	if goal then
		local sharp = if sh.sharp and finite(sh.sharp) and sh.sharp > 0 then sh.sharp else PetLogic.FOLLOW_SHARPNESS
		local step = (goal - cur) * (1 - math.exp(-sharp * dt))
		local maxStep = cap * dt
		if step.Magnitude > maxStep then
			step = step.Unit * maxStep
		end
		pos = cur + step
		if settling then
			local d = Vector3.new(pos.X - ownerPos.X, 0, pos.Z - ownerPos.Z).Magnitude
			settling = math.abs(d - sh.rest) > 0.1
		end
	end
	local d = Vector3.new(pos.X - ownerPos.X, 0, pos.Z - ownerPos.Z)
	if d.Magnitude > sh.leash then
		local leashed = d.Unit * sh.leash
		pos = Vector3.new(ownerPos.X + leashed.X, pos.Y, ownerPos.Z + leashed.Z)
	end

	local moved = Vector3.new(pos.X - cur.X, 0, pos.Z - cur.Z)
	local petSpeed = if dt > 0 then moved.Magnitude / dt else 0
	local yaw = if finite(f.yaw) then f.yaw else PetLogic.yawOf(heading)
	if petSpeed > 0.5 then
		yaw = PetLogic.dampYaw(yaw, PetLogic.yawOf(moved), PetLogic.FOLLOW_TURN_RATE, dt)
	else
		yaw = PetLogic.dampYaw(yaw, PetLogic.yawOf(heading), PetLogic.FOLLOW_IDLE_TURN_RATE, dt)
	end
	return { pos = pos, yaw = yaw, heading = heading, settling = settling, speed = petSpeed }
end

-- A resolved camera layout is directional. After a glide or a separation
-- push, relaxing only the radius can leave a tusk across the sight line.
function PetLogic.settleSlot(f: Follow, root: Vector3, heading: Vector3, shape: FollowShape, dt: number): Follow
	local target = PetLogic.followTarget(root, heading, shape)
	local delta = Vector3.new(target.X - f.pos.X, 0, target.Z - f.pos.Z)
	local elapsed = math.clamp(dt, 0, 0.1)
	local step = delta * (1 - math.exp(-14 * elapsed))
	local cap = 36 * elapsed
	if step.Magnitude > cap then
		step = step.Unit * cap
	elseif delta.Magnitude < 0.01 and elapsed > 0 then
		step = delta
	end
	return {
		pos = f.pos + step,
		yaw = PetLogic.dampYaw(f.yaw, PetLogic.yawOf(heading), PetLogic.FOLLOW_TURN_RATE, elapsed),
		heading = heading,
		settling = false,
		speed = if elapsed > 0 then step.Magnitude / elapsed else 0,
	}
end

-- How far the nearest edge of a pet centred at `point` can be from the owner's root, in the worst
-- facing: the horizontal distance shrinks by `reach` (FollowShape.reach), the height difference stays.
function PetLogic.edgeDistance(point: Vector3, root: Vector3, reach: number?): number
	local v = point - root
	local r = if reach and finite(reach) and reach > 0 then reach else 0
	local h = math.max(Vector3.new(v.X, 0, v.Z).Magnitude - r, 0)
	return math.sqrt(h * h + v.Y * v.Y)
end

-- Final placement guard: pulls the pet centre `point` in until its nearest edge (see edgeDistance)
-- is at most `max` (default FOLLOW_MAX) studs from the owner's root; with several followers a pet's
-- formation slot may sit further out (Logic/FollowFormation, at most 12). A NaN or infinite point lands
-- on the root.
function PetLogic.leash(point: Vector3, root: Vector3, reach: number?, max: number?): Vector3
	local v = point - root
	local r = if reach and finite(reach) and reach > 0 then reach else 0
	local cap = if max and finite(max) and max > 0 then max else PetLogic.FOLLOW_MAX
	local flatV = Vector3.new(v.X, 0, v.Z)
	local hm = flatV.Magnitude
	if not (finite(hm) and finite(v.Y)) then
		return root
	end
	local edge = math.max(hm - r, 0)
	local m = math.sqrt(edge * edge + v.Y * v.Y)
	if m <= cap then
		return point
	end
	local k = cap / m
	local dir = if hm > 1e-6 then flatV / hm else Vector3.zero
	return root + dir * (edge * k + math.min(hm, r)) + Vector3.new(0, v.Y * k, 0)
end

-- Collection order: rarity tier (high first), species name, size (large first), oldest first.
function PetLogic.sortIds(pets: { [string]: any }, ids: { string })
	local function key(id: string): (number, string, number, number)
		local rec = pets[id]
		local sp = PetsConfig.byId[rec.sp]
		return PetLogic.tier(rec), if sp then sp.name else rec.sp, rec.sz or 1, rec.at or 0
	end
	table.sort(ids, function(a, b)
		local ta, na, sa, aa = key(a)
		local tb, nb, sb, ab = key(b)
		if ta ~= tb then
			return ta > tb
		elseif na ~= nb then
			return na < nb
		elseif sa ~= sb then
			return sa > sb
		elseif aa ~= ab then
			return aa < ab
		end
		return a < b
	end)
end

-- Evolution (R9, PET-02) ------------------------------------------------------------------------------
-- 3 pets of the same species, variant and star, none locked, offered in a trade or bound, become 1
-- pet one star higher that keeps the largest size of the three (visual only since rev 51). Free and
-- deterministic. Exhibited and following pets may evolve (R9 does not exclude them): the result takes
-- the lowest exhibit slot an input held and becomes the follower if an input was.

-- Why a pet cannot be used in an evolution (R9 + R10, R15): the reason code the server answers.
export type EvolveBlock = "Under review" | "locked" | "bound" | "in trade"

-- `sk`: the best Spark grade of the three (R9, rev 39; a missing one counts as C+, as after a load).
export type EvolveResult = { sp: string, sz: number, va: string, stars: number, sk: number }

export type EvolvePlan = {
	ids: { string }, -- the inputs, in request order
	result: EvolveResult,
	slot: string?, -- exhibit slot the result takes (the lowest slot an input held)
	cleared: { string }, -- other exhibit slots that held an input (they become free)
	follower: boolean, -- an input followed: the result follows instead (R40: in that input's place)
}

-- What the Collection panel needs to show the Evolve button of one pet (`evolvePicks`).
export type EvolveOffer = {
	ids: { string }?, -- the full set to send (the pet itself first), nil when not ready
	have: number, -- usable pets of its kind, itself included (capped at EVOLVE_INPUTS)
	need: number,
	reason: string?, -- why not: a block of the pet itself, "max stars" or "need more"
	lockedMatches: number, -- matching pets that are locked (the hint to unlock them)
}

local function isFinite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

-- Species, variant and star: what must be equal (size and Spark may differ, R9).
function PetLogic.evolveKey(record: any): string
	return `{record.sp}|{record.va}|{record.stars}`
end

function PetLogic.evolveBlock(record: any, id: string, trade: { [string]: boolean }?): EvolveBlock?
	if record.fz then
		return "Under review"
	end
	if record.lk == true then
		return "locked"
	elseif record.bd == true then
		return "bound"
	elseif trade and trade[id] then
		return "in trade"
	end
	return nil
end

-- A star count that can still go up: a whole number 1 .. MAX_STAR - 1.
local function evolvableStars(stars: any): boolean
	return isFinite(stars) and stars == math.floor(stars) and stars >= 1 and stars < PetLogic.MAX_STAR
end

-- One pass over the whole inventory, including partners hidden by a filter.
-- Pick and sort the actual ingredients only when the player inspects a pet.
function PetLogic.evolveReady(pets: { [string]: any }, guards: Guards): { [string]: boolean }
	local ready: { [string]: boolean } = {}
	if guards.hold then
		return ready
	end
	local groups: { [string]: { string } } = {}
	for id, pet in pets do
		if not evolvableStars(pet.stars) or PetLogic.evolveBlock(pet, id, guards.trade) then
			continue
		end
		local key = PetLogic.evolveKey(pet)
		local group = groups[key]
		if not group then
			group = {}
			groups[key] = group
		end
		if #group < PetLogic.EVOLVE_INPUTS then
			table.insert(group, id)
			if #group == PetLogic.EVOLVE_INPUTS then
				for _, partner in group do
					ready[partner] = true
				end
			end
		else
			ready[id] = true
		end
	end
	return ready
end

-- A client-sent evolution request: a plain array of exactly EVOLVE_INPUTS distinct uid strings.
function PetLogic.parseEvolve(value: any): ({ string }?, string?)
	if type(value) ~= "table" then
		return nil, "args"
	end
	local need = PetLogic.EVOLVE_INPUTS
	local n = 0
	local seen: { [string]: boolean } = {}
	for k, v in value do
		n += 1
		if n > need or type(k) ~= "number" or k ~= math.floor(k) or k < 1 or k > need then
			return nil, "args"
		end
		if not PetLogic.isUid(v) then
			return nil, "args"
		end
		if seen[v] then
			return nil, "duplicate"
		end
		seen[v] = true
	end
	if n ~= need then
		return nil, "args"
	end
	local ids = table.create(need)
	for i = 1, need do
		ids[i] = value[i]
	end
	return ids, nil
end

-- The evolution plan for a request (server and tests). `profile` needs `pets`, `exhibit` (slot key ->
-- uid) and `followers`; `trade` is the set of pets offered in the player's open trade. The request is
-- all or nothing: any bad, foreign, blocked or mismatched uid rejects it with a reason and nothing is
-- planned. Reasons: args, duplicate, not owned, locked, bound, in trade, no match, max stars.
function PetLogic.planEvolve(profile: any, value: any, trade: { [string]: boolean }?): (EvolvePlan?, string?)
	if Freeze.held(profile, os.time()) then
		return nil, "Under review"
	end
	local ids, reason = PetLogic.parseEvolve(value)
	if not ids then
		return nil, reason
	end
	local pets = profile.pets
	for _, id in ids do
		if type(pets[id]) ~= "table" then
			return nil, "not owned"
		end
	end
	for _, id in ids do
		local block = PetLogic.evolveBlock(pets[id], id, trade)
		if block then
			return nil, block
		end
	end
	local first = pets[ids[1]]
	local key = PetLogic.evolveKey(first)
	for _, id in ids do
		if PetLogic.evolveKey(pets[id]) ~= key then
			return nil, "no match"
		end
	end
	if not PetsConfig.byId[first.sp] or type(first.va) ~= "string" then
		return nil, "no match"
	end
	if isFinite(first.stars) and first.stars >= PetLogic.MAX_STAR then
		return nil, "max stars"
	end
	if not evolvableStars(first.stars) then
		return nil, "no match"
	end
	local size: number? = nil
	local grades: { number } = {}
	for _, id in ids do
		local rec = pets[id]
		if isFinite(rec.sz) and (size == nil or rec.sz > size) then
			size = rec.sz
		end
		table.insert(grades, SparkLogic.sanitize(rec.sk)) -- never a nil hole: a missing grade is C+
	end
	-- exhibit slots held by inputs: the lowest goes to the result, the others are freed
	local inputs: { [string]: boolean } = {}
	for _, id in ids do
		inputs[id] = true
	end
	local held: { string } = {}
	if type(profile.exhibit) == "table" then
		for slot, id in profile.exhibit do
			if type(slot) == "string" and type(id) == "string" and inputs[id] then
				table.insert(held, slot)
			end
		end
	end
	table.sort(held, function(a: string, b: string): boolean
		local na, nb = tonumber(a), tonumber(b)
		if na and nb and na ~= nb then
			return na < nb
		end
		return a < b
	end)
	local slot = held[1]
	local cleared = {}
	for i = 2, #held do
		table.insert(cleared, held[i])
	end
	local follower = false
	if type(profile.followers) == "table" then
		for _, id in profile.followers do
			follower = follower or inputs[id] == true
		end
	end
	return {
		ids = ids,
		result = {
			sp = first.sp,
			sz = size or 1,
			va = first.va,
			stars = first.stars + 1,
			sk = SparkLogic.best(grades),
		},
		slot = slot,
		cleared = cleared,
		follower = follower,
	},
		nil
end

-- The set the Collection panel proposes for pet `id`: the pet itself plus the two usable pets of its
-- kind with the lowest Spark grade (owner 2026-12-04: "merging pets must not unpredictably destroy a
-- high Spark"), then the smallest, then the oldest, so higher grades stay for the next evolution
-- and the choice is the same every time. The server re-checks the exact set.
function PetLogic.evolvePicks(pets: { [string]: any }, id: string, trade: { [string]: boolean }?): EvolveOffer
	local need = PetLogic.EVOLVE_INPUTS
	local offer: EvolveOffer = { ids = nil, have = 0, need = need, reason = nil, lockedMatches = 0 }
	local base = pets[id]
	if type(base) ~= "table" then
		offer.reason = "not owned"
		return offer
	end
	local key = PetLogic.evolveKey(base)
	local partners = {}
	for otherId, rec in pets do
		if otherId ~= id and type(rec) == "table" and PetLogic.evolveKey(rec) == key then
			local block = PetLogic.evolveBlock(rec, otherId, trade)
			if block == "locked" then
				offer.lockedMatches += 1
			elseif block == nil then
				table.insert(partners, otherId)
			end
		end
	end
	local own = PetLogic.evolveBlock(base, id, trade)
	offer.have = math.min(need, #partners + (if own then 0 else 1))
	if isFinite(base.stars) and base.stars >= PetLogic.MAX_STAR then
		offer.reason = "max stars"
		return offer
	elseif own then
		offer.reason = own
		return offer
	elseif not evolvableStars(base.stars) then
		offer.reason = "no match"
		return offer
	elseif #partners < need - 1 then
		offer.reason = "need more"
		return offer
	end
	table.sort(partners, function(a: string, b: string): boolean
		local ra, rb = pets[a], pets[b]
		local ka, kb = SparkLogic.sanitize(ra.sk), SparkLogic.sanitize(rb.sk)
		if ka ~= kb then
			return ka < kb
		end
		local sa, sb = ra.sz or 0, rb.sz or 0
		if sa ~= sb then
			return sa < sb
		end
		local ta, tb = ra.at or 0, rb.at or 0
		if ta ~= tb then
			return ta < tb
		end
		return a < b
	end)
	local ids = { id }
	for i = 1, need - 1 do
		table.insert(ids, partners[i])
	end
	offer.ids = ids
	return offer
end

-- The highest Spark grade an evolution of `ids` uses up: the result keeps the best grade of the
-- inputs (R9), so this is the best of the others; 0 when nothing is lost (one input or no pets).
function PetLogic.evolveLoss(pets: { [string]: any }, ids: { string }): number
	local grades = {}
	for _, id in ids do
		local rec = pets[id]
		if type(rec) == "table" then
			table.insert(grades, SparkLogic.sanitize(rec.sk))
		end
	end
	table.sort(grades, function(a: number, b: number): boolean
		return a > b
	end)
	return grades[2] or 0
end

return PetLogic
