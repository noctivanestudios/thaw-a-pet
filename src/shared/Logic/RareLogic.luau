--!strict
-- Rare rest (GAME_SPEC R35, §3 Rare rest, §4 Rare rest; RAR-01). Pure: no Instances, no services. It
-- decides which Legendary-or-rarer tiers are open at a time `t`, applies a spawn, gives the starting
-- rests and zeroes the resting weights. It takes its Random from the caller, so the tests and the
-- server (Systems/RareRest) use the same code. Times are seconds on the caller's clock.
--
-- * Clock: per server and zone, one shared clock (every rare tier) and one own clock per tier with an
--   EconomyData `rare.own` range (Mythic to Divine); a clock holds the time its rest ends. A tier is
--   open when the shared clock and its own clock have both run out. Legendary uses the shared clock.
-- * A rare spawn of tier T starts two rests: the shared clock 30-60 min, T's own clock T's range. Each
--   rest is a whole number of seconds, uniform in its range; a rest only ever moves a clock later.
-- * Start: every clock starts resting (shared `startShared`, 0-30 min; each own clock 0 to its tier's
--   minimum rest), and the first fill of a zone holds no rare tier at all (`ALL`).
-- * The roll (IceLogic.rollClass `opts.resting`): a resting tier weighs 0 and the class's other tiers
--   keep their ratios; IceLogic.fitTier and SpeciesConditions.fitTier never pick a resting tier.
-- * Core Ice (COR-01, `coreEvent`): lobby clocks with the same ranges; contributors rolled in random
--   order; a rare roll while the lobby rests falls to the Titan table's open tiers; at most one rare
--   reward per event, and the first one starts the lobby's rests.
-- Never bought, never shown: nothing here reads a purchase, and the clocks never leave the server.

local EconomyData = require(script.Parent.Parent.Config.EconomyData) :: any
local Rarities = require(script.Parent.Parent.Config.Rarities)
local RareWindows = require(script.Parent.Parent.Config.RareWindows)
local UiText = require(script.Parent.Parent.Config.UiText)

local RareLogic = {}

export type Clock = { shared: number, own: { [string]: number } }
export type Resting = { [string]: boolean }

local R = EconomyData.rare
assert(type(R) == "table", "EconomyData.rare is missing")

local function range(v: any, what: string): { number }
	assert(
		type(v) == "table"
			and type(v[1]) == "number"
			and type(v[2]) == "number"
			and v[1] >= 0
			and v[2] >= v[1]
			and v[1] == math.floor(v[1])
			and v[2] == math.floor(v[2]),
		`EconomyData.rare.{what}: want [lo, hi] whole minutes`
	)
	return { v[1], v[2] }
end

-- Ranges in minutes (EconomyData.rare), checked at load.
RareLogic.SHARED = range(R.sharedMinutes, "sharedMinutes")
RareLogic.START_SHARED = range(R.startShared, "startShared")
RareLogic.OWN = {} :: { [string]: { number } }
for tier, v in R.own do
	assert(table.find(RareWindows.TIERS, tier), `EconomyData.rare.own.{tier}: not a rare tier`)
	RareLogic.OWN[tier] = range(v, `own.{tier}`)
end

-- The rare tiers (RareWindows.TIERS), each checked against Config/Rarities: Legendary and every
-- tier above it, nothing below.
local LOWEST = (Rarities.byId[RareWindows.TIERS[1]] :: any).tier :: number
for _, id in RareWindows.TIERS do
	assert(Rarities.byId[id] ~= nil, `RareWindows.TIERS: unknown rarity {id}`)
end
for _, r in Rarities.list do
	assert(
		(r.tier >= LOWEST) == (table.find(RareWindows.TIERS, r.id) ~= nil),
		`RareWindows.TIERS must be Legendary and every tier above it ({r.id})`
	)
end

-- Every rare tier resting: the first fill of a zone (R35 "the first fill holds no rare block").
RareLogic.ALL = {} :: Resting
for _, id in RareWindows.TIERS do
	RareLogic.ALL[id] = true
end
table.freeze(RareLogic.ALL)

-- Whether a rarity id is Legendary or rarer (rests and beacons).
function RareLogic.isRare(rarity: any): boolean
	return type(rarity) == "string" and RareLogic.ALL[rarity] == true
end

-- A rest in whole seconds, uniform over [lo, hi] minutes (both ends included).
function RareLogic.seconds(rng: Random, loMinutes: number, hiMinutes: number): number
	return rng:NextInteger(loMinutes * 60, hiMinutes * 60)
end

-- A fresh zone (or lobby) clock at time `now`: every clock already resting (R35 server start).
function RareLogic.newClock(now: number, rng: Random): Clock
	local own: { [string]: number } = {}
	for _, id in RareWindows.TIERS do
		local r = RareLogic.OWN[id]
		if r then
			own[id] = now + RareLogic.seconds(rng, 0, r[1])
		end
	end
	return { shared = now + RareLogic.seconds(rng, RareLogic.START_SHARED[1], RareLogic.START_SHARED[2]), own = own }
end

-- Whether rare tier `tier` may spawn at `now` (a tier below Legendary is always open).
function RareLogic.isOpen(clock: Clock, tier: string, now: number): boolean
	if not RareLogic.isRare(tier) then
		return true
	end
	if clock.shared > now then
		return false
	end
	local own = clock.own[tier]
	return own == nil or own <= now
end

-- The rare tiers resting at `now` (a set; empty when all are open).
function RareLogic.resting(clock: Clock, now: number): Resting
	local out: Resting = {}
	for _, id in RareWindows.TIERS do
		if not RareLogic.isOpen(clock, id, now) then
			out[id] = true
		end
	end
	return out
end

-- A rare spawn of `tier` at `now`: the shared rest and the tier's own rest start (a rest only moves a
-- clock later). Returns the two rests' lengths in seconds (own 0 for Legendary). Below Legendary: no-op.
function RareLogic.spawned(clock: Clock, tier: string, now: number, rng: Random): (number, number)
	if not RareLogic.isRare(tier) then
		return 0, 0
	end
	local shared = RareLogic.seconds(rng, RareLogic.SHARED[1], RareLogic.SHARED[2])
	clock.shared = math.max(clock.shared, now + shared)
	local r = RareLogic.OWN[tier]
	local own = 0
	if r then
		own = RareLogic.seconds(rng, r[1], r[2])
		clock.own[tier] = math.max(clock.own[tier] or 0, now + own)
	end
	return shared, own
end

-- QA (Studio only, Systems/RareRest): every rest of the clock ends at `now`.
function RareLogic.open(clock: Clock, now: number)
	clock.shared = math.min(clock.shared, now)
	for id, t in clock.own do
		clock.own[id] = math.min(t, now)
	end
end

-- A copy of `weights` (rarity id -> weight) without the resting tiers (R35: they weigh 0).
function RareLogic.zero(weights: { [string]: number }, resting: Resting?): { [string]: number }
	local out: { [string]: number } = {}
	for id, w in weights do
		if not (resting and resting[id]) then
			out[id] = w
		end
	end
	return out
end

-- A tier's rest range in minutes as the Bestiary shows it (§3 table): Legendary the shared range, the
-- others their own range.
function RareLogic.restRange(tier: string): { number }?
	if not RareLogic.isRare(tier) then
		return nil
	end
	return RareLogic.OWN[tier] or RareLogic.SHARED
end

-- "30-60 min" or, when both ends are whole hours, "1-2 h".
function RareLogic.rangeText(r: { number }): string
	local T = UiText.rare
	if r[1] % 60 == 0 and r[2] % 60 == 0 and r[1] >= 60 then
		return string.format(T.hours, r[1] // 60, r[2] // 60)
	end
	return string.format(T.minutes, r[1], r[2])
end

-- The rest line a Legendary-or-rarer chance line adds in the Bestiary ("at most 1 per zone every
-- 30-60 min"); nil for any other tier.
function RareLogic.restText(tier: string): string?
	local r = RareLogic.restRange(tier)
	if not r then
		return nil
	end
	return string.format(UiText.rare.rest, RareLogic.rangeText(r))
end

-- Core Ice (COR-01): the rewards of one event. `who` are the contributors; they are rolled in a random
-- order (Fisher-Yates on `rng`). `draw(resting)` rolls a reward tier from the event's table;
-- `fallback(resting)` rolls the Titan table's open tiers. A rare draw while the lobby rests, or after
-- this event already gave one, falls to `fallback`. The first rare reward starts the lobby's rests.
-- Returns one { who, tier } per contributor, in the order they were rolled.
function RareLogic.coreEvent<T>(
	clock: Clock,
	who: { T },
	now: number,
	rng: Random,
	draw: (Resting) -> string,
	fallback: (Resting) -> string
): { { who: T, tier: string } }
	local order = table.clone(who)
	for i = #order, 2, -1 do
		local j = rng:NextInteger(1, i)
		order[i], order[j] = order[j], order[i]
	end
	local out: { { who: T, tier: string } } = {}
	local given = false
	for _, w in order do
		local resting = if given then RareLogic.ALL else RareLogic.resting(clock, now)
		local tier = draw(resting)
		if RareLogic.isRare(tier) and (given or resting[tier]) then
			tier = fallback(if given then RareLogic.ALL else resting)
		end
		if RareLogic.isRare(tier) then
			given = true
			RareLogic.spawned(clock, tier, now, rng)
		end
		table.insert(out, { who = w, tier = tier })
	end
	return out
end

export type BeaconLook = {
	core: Color3, -- the column's colour (normal blending at RareWindows.BEACON.brightness)
	rim: Color3, -- the darker outline behind it
	width0: number, -- core width at the base (studs)
	width1: number, -- core width at the top
	rim0: number, -- rim width at the base
	rim1: number, -- rim width at the top
}

-- The beacon's look at `dist` studs from the camera (§8 Rare beacon; RareWindows.BEACON). Near, the
-- column has its base width (`width`, or `lowWidth` with Low effects); far off it widens so its base
-- never subtends less than the mode minimum. Full effects taper it to `taper` at the top; Low effects draw it
-- straight. The rim is `rimScale` wider, in the colour `rimShade` towards black.
function RareLogic.beaconLook(color: Color3, dist: number, low: boolean): BeaconLook
	local B = RareWindows.BEACON
	local d = if dist == dist and dist > 0 then dist else 0
	local near = if low then B.lowWidth else B.width
	local w0 = math.max(near, d * (if low then B.lowMinAngle else B.minAngle))
	local w1 = if low then w0 else w0 * B.taper
	return {
		core = color,
		rim = color:Lerp(Color3.new(0, 0, 0), B.rimShade),
		width0 = w0,
		width1 = w1,
		rim0 = w0 * B.rimScale,
		rim1 = w1 * B.rimScale,
	}
end

-- Beacons (§8 Rare beacon): the keys of at most `max` candidates nearest to `from`, nearest first
-- (ties by key, so every frame picks the same set).
function RareLogic.nearest(list: { { key: string, pos: Vector3 } }, from: Vector3, max: number): { [string]: boolean }
	local sorted = table.clone(list)
	table.sort(sorted, function(a, b)
		local da, db = (a.pos - from).Magnitude, (b.pos - from).Magnitude
		if da ~= db then
			return da < db
		end
		return a.key < b.key
	end)
	local out: { [string]: boolean } = {}
	for i = 1, math.min(max, #sorted) do
		out[sorted[i].key] = true
	end
	return out
end

return RareLogic
