--!strict
-- Great Ice rules (GAME_SPEC R47, §4 Great Ice, §5 `greatIce`; spec rev 147, SCAR-06). Pure: no services,
-- no Instances. Systems/GreatIce runs them; the Bestiary (Logic/AlbumLogic) reads the reward odds.
--
-- * Clock. One per server, counting OCCUPIED seconds only: while at least one player whose Heartwood
--   is open stands in it. The gap is min(120, 10 - 50 ln(1 - u)) minutes (u uniform in [0, 1)), drawn
--   when the clock starts and after every event. Memoryless after its 10 minutes, so a server that just
--   had its event is no worse than a fresh one (tools/sim/great_ice_sim.mjs).
-- * Presence. Seconds a player has stood in this server's Heartwood (open) since joining; server memory,
--   lost on leaving.
-- * Eligibility, set at the announcement: the Heartwood is open, presence >= 600 s, and fewer than 2 full
--   rewards this UTC day (profile `greatIce = { day, n }`, day = os.time() // 86400).
-- * Outcome at the crack, per melter still in the server: a full reward needs eligibility, still under
--   the cap, and the contributor rule (a closed line or half a fair share, EventIceLogic.contributor);
--   any other melter gets PARTIAL of the Coins; a watcher (no melt) or a player who left gets nothing.
-- * Reward pet: the Scar's Core pool with every tier below Legendary removed, species equally likely
--   within a tier, rolled with the area "inner" (rev 148's inner-only species are in its pools), always
--   the Radiant look and src "great". R35 exempt (no rest is checked or started).
-- * Coins: max(300 s of exhibit income, 400 x the Scar's base income x the coin multiplier) x
--   clamp(share x n, 0.5, 1.5) (EventIceLogic.coins); a partial reward half of that.

local GreatIce = require(script.Parent.Parent.Config.GreatIce)
local Biomes = require(script.Parent.Parent.Config.Biomes)
local Rarities = require(script.Parent.Parent.Config.Rarities)
local Pets = require(script.Parent.Parent.Config.Pets)
local HeartwoodLayout = require(script.Parent.Parent.HeartwoodLayout)
local IceLogic = require(script.Parent.IceLogic)
local EventIceLogic = require(script.Parent.EventIceLogic)
local SpeciesConditions = require(script.Parent.SpeciesConditions)
local HeartwoodLogic = require(script.Parent.HeartwoodLogic)

local GreatIceLogic = {}

local FLOOR_TIER = (Rarities.byId[GreatIce.FLOOR] :: Rarities.Rarity).tier
GreatIceLogic.FLOOR_TIER = FLOOR_TIER

local function finite(v: any): boolean
	return type(v) == "number" and v == v and v > -math.huge and v < math.huge
end

local function whole(v: any): boolean
	return finite(v) and math.floor(v) == v
end

-- Clock --------------------------------------------------------------------------------------------------

-- The gap in minutes for a uniform draw u in [0, 1): min(GAP_MAX, GAP_MIN - GAP_MEAN x ln(1 - u)), always
-- GAP_MIN..GAP_MAX (a bad u reads as 0, the shortest gap).
function GreatIceLogic.gap(u: number): number
	local x = if finite(u) then math.clamp(u, 0, 1) else 0
	local lo, mean, hi = GreatIce.GAP_MIN / 60, GreatIce.GAP_MEAN / 60, GreatIce.GAP_MAX / 60
	if x >= 1 then
		return hi
	end
	return math.clamp(lo - mean * math.log(1 - x), lo, hi)
end

-- One gap in seconds from the server's own stream.
function GreatIceLogic.draw(rng: Random): number
	return GreatIceLogic.gap(rng:NextNumber()) * 60
end

-- The occupied seconds left after one clock step of `dt` seconds (clamped to 0..STEP_MAX): it counts down
-- only while `occupied`.
function GreatIceLogic.tick(left: number, occupied: boolean, dt: number): number
	local d = if finite(dt) then math.clamp(dt, 0, GreatIce.STEP_MAX) else 0
	return if occupied then left - d else left
end

-- Whether the announcement is due.
function GreatIceLogic.due(left: number): boolean
	return left <= 0
end

-- Where a player stands for the clock: `inside` (ZoneLogic.partAt is the Heartwood's part) and `open`
-- (their Heartwood is open). Only both together count, for the clock and for presence.
export type Spot = { inside: boolean, open: boolean }

function GreatIceLogic.counts(spot: Spot): boolean
	return spot.inside == true and spot.open == true
end

-- Whether any player occupies the Heartwood (the clock runs).
function GreatIceLogic.occupied(spots: { Spot }): boolean
	for _, s in spots do
		if GreatIceLogic.counts(s) then
			return true
		end
	end
	return false
end

-- A player's presence after one step (seconds, cumulative): + dt (clamped) while they count.
function GreatIceLogic.presence(seconds: number, spot: Spot, dt: number): number
	local s = if finite(seconds) and seconds > 0 then seconds else 0
	if not GreatIceLogic.counts(spot) then
		return s
	end
	return s + (if finite(dt) then math.clamp(dt, 0, GreatIce.STEP_MAX) else 0)
end

-- Daily cap ----------------------------------------------------------------------------------------------

export type Record = { day: number, n: number }

-- The UTC day index of `now` (os.time()).
function GreatIceLogic.day(now: number): number
	return if finite(now) and now > 0 then math.floor(now / GreatIce.DAY) else 0
end

-- Full rewards on `now`'s UTC day (a record of another day counts 0).
function GreatIceLogic.today(record: any, now: number): number
	if type(record) ~= "table" or record.day ~= GreatIceLogic.day(now) or not whole(record.n) then
		return 0
	end
	return math.clamp(record.n, 0, GreatIce.CAP)
end

function GreatIceLogic.underCap(record: any, now: number): boolean
	return GreatIceLogic.today(record, now) < GreatIce.CAP
end

-- Counts one full reward on `now`'s day (a new day starts at 0). Returns the record (`record` is changed
-- in place when it is a table; a broken one is replaced).
function GreatIceLogic.recordFull(record: any, now: number): Record
	local n = GreatIceLogic.today(record, now)
	local out: Record = if type(record) == "table" then record else { day = 0, n = 0 }
	out.day = GreatIceLogic.day(now)
	out.n = math.min(GreatIce.CAP, n + 1)
	return out
end

-- Eligibility (set at the announcement) ------------------------------------------------------------------

export type Candidate = { open: boolean, presence: number, record: any, now: number }

-- Whether a player is eligible, and the first reason they are not ("closed" | "presence" | "cap").
function GreatIceLogic.eligible(c: Candidate): (boolean, string?)
	if c.open ~= true then
		return false, "closed"
	end
	if not (finite(c.presence) and c.presence >= GreatIce.PRESENCE) then
		return false, "presence"
	end
	if not GreatIceLogic.underCap(c.record, c.now) then
		return false, "cap"
	end
	return true, nil
end

-- The reward of a melter at the crack (§12 GreatIceReward): kind "full" | "coins", or nil for nobody's
-- (a watcher). `eligible`: set at the announcement and the Heartwood still open; `underCap`: checked again
-- now (profile); `contributor`: EventIceLogic.contributor; `melted`: any line length or a closed line.
-- Reasons: "ok" | "presence" (not eligible at the announcement) | "cap" | "share" (under half a share).
export type Melter = { eligible: boolean, underCap: boolean, contributor: boolean, melted: boolean }
function GreatIceLogic.outcome(m: Melter): (string?, string)
	if not m.melted then
		return nil, "none"
	end
	if not m.eligible then
		return "coins", if m.underCap then "presence" else "cap"
	end
	if not m.underCap then
		return "coins", "cap"
	end
	if not m.contributor then
		return "coins", "share"
	end
	return "full", "ok"
end

-- Coins --------------------------------------------------------------------------------------------------

-- The full Coins amount before the share: max(INCOME_SECONDS x income per second, MIN_BASES x the Scar's
-- base income x the coin multiplier (at least 1)); whole Coins.
function GreatIceLogic.amount(incomePerSec: number, coinMult: number): number
	local ips = if finite(incomePerSec) and incomePerSec > 0 then incomePerSec else 0
	local mult = if finite(coinMult) then math.max(coinMult, 1) else 1
	local scar = Biomes.byId[GreatIce.ZONE] :: Biomes.Biome
	local v = math.max(ips * GreatIce.INCOME_SECONDS, GreatIce.MIN_BASES * scar.rules.income * mult)
	return if finite(v) then math.floor(v) else 0
end

-- A melter's Coins: the amount x clamp(share x n, 0.5, 1.5) for a full reward, PARTIAL of that otherwise.
function GreatIceLogic.coins(amount: number, share: number, n: number, full: boolean): number
	local c = EventIceLogic.coins(amount, share, n)
	return if full then c else math.floor(c * GreatIce.PARTIAL)
end

-- Settling a cracked block ------------------------------------------------------------------------------

export type Work = { length: number, lines: number }
export type Standing = { eligible: boolean, underCap: boolean, amount: number }
export type Payout = { kind: string, reason: string, coins: number, share: number, n: number }

-- Every present melter's payout at the crack. `work`: the share's work by participant (a leaver's entry is
-- already gone, Systems/Ice.playerLeft, but their melt stays in `total`); `present`: the participants
-- still in the server; `standing(who)`: their eligibility (set at the announcement, Heartwood still open),
-- whether they are still under the cap now, and their full Coins amount (GreatIceLogic.amount); nil skips
-- them. n = the present participants who melted (at least 1). A watcher (no melt) gets no entry.
function GreatIceLogic.settle(
	work: { [any]: Work },
	total: number,
	present: { any },
	standing: (any) -> Standing?
): { [any]: Payout }
	local melters: { any } = {}
	for _, who in present do
		local w = work[who]
		if w and ((finite(w.length) and w.length > 0) or (finite(w.lines) and w.lines >= 1)) then
			table.insert(melters, who)
		end
	end
	local n = math.max(1, #melters)
	local out: { [any]: Payout } = {}
	for _, who in melters do
		local w = work[who]
		local st = standing(who)
		if not st then
			continue
		end
		local kind, reason = GreatIceLogic.outcome({
			eligible = st.eligible,
			underCap = st.underCap,
			contributor = EventIceLogic.contributor(w.lines, w.length, total, n),
			melted = true,
		})
		if kind then
			local mine = EventIceLogic.share(w.length, total)
			out[who] = {
				kind = kind,
				reason = reason,
				coins = GreatIceLogic.coins(st.amount, mine, n, kind == "full"),
				share = mine,
				n = n,
			}
		end
	end
	return out
end

-- Strength -----------------------------------------------------------------------------------------------

function GreatIceLogic.plan(n: number): EventIceLogic.Plan
	return EventIceLogic.plan(GreatIce.STRENGTH :: EventIceLogic.Strength, n)
end

-- The spec's lines per layer for n (clamp(n + 4, 8, 20), before the face's cap `hi`).
function GreatIceLogic.specLines(n: number): number
	local s = GreatIce.STRENGTH
	return EventIceLogic.lines(n, s.plus, s.lo, GreatIce.LINES_SPEC_MAX)
end

function GreatIceLogic.factor(dwell: number, n: number): number
	local s = GreatIce.STRENGTH
	return EventIceLogic.factor(dwell, EventIceLogic.work(n, s.w1, s.exp))
end

-- How many of `points` stand in the court (HeartwoodLayout.COURT, flat).
function GreatIceLogic.inCourt(points: { Vector3 }): number
	local c = HeartwoodLayout.COURT
	local n = 0
	for _, p in points do
		local dx, dz = p.X - c.centre.X, p.Z - c.centre.Z
		if dx * dx + dz * dz <= c.radius * c.radius then
			n += 1
		end
	end
	return n
end

-- Reward roll --------------------------------------------------------------------------------------------

-- The tiers the reward never holds (below FLOOR), as RollOptions.resting: rollClass draws the Core
-- class's other tiers in their own ratios.
GreatIceLogic.BELOW = {} :: { [string]: boolean }
for _, r in Rarities.list do
	if r.tier < FLOOR_TIER then
		GreatIceLogic.BELOW[r.id] = true
	end
end

-- The reward's tier weights: the Scar's Core class weights (IceLogic.classWeights: tiers the zone has
-- species of) from FLOOR up.
function GreatIceLogic.tierWeights(): { [string]: number }
	local out: { [string]: number } = {}
	for id, w in IceLogic.classWeights(GreatIce.ZONE, GreatIce.CLASS) do
		if not GreatIceLogic.BELOW[id] then
			out[id] = w
		end
	end
	return out
end

-- The tier shares (0..1, summing to 1).
function GreatIceLogic.tierShares(): { [string]: number }
	local w = GreatIceLogic.tierWeights()
	local total = 0
	for _, v in w do
		total += v
	end
	local out: { [string]: number } = {}
	for id, v in w do
		out[id] = if total > 0 then v / total else 0
	end
	return out
end

-- Each species' chance in a reward (sums to 1; the Bestiary's "X% of Great Ice"): its tier's share over
-- the species the Core class may hold in that tier (all of them). `byRarity` (tests): a zone's species by
-- tier (default Pets.byBiomeRarity of the Scar, which holds rev 148's inner-only species too).
function GreatIceLogic.speciesOdds(byRarity: { [string]: { any } }?): { [string]: number }
	local tiers = byRarity or Pets.byBiomeRarity[GreatIce.ZONE] or {}
	local out: { [string]: number } = {}
	for id, share in GreatIceLogic.tierShares() do
		local list: { any } = {}
		if byRarity then
			list = tiers[id] or {}
		else
			list = IceLogic.allowed(GreatIce.ZONE, id, GreatIce.CLASS)
		end
		for _, sp in list do
			out[sp.id] = share / #list
		end
	end
	return out
end

-- The species context of the roll: the live time and weather (R25) with the area "inner" (rev 148's area
-- condition; a context field the area-aware SpeciesConditions reads).
function GreatIceLogic.context(base: SpeciesConditions.Context): SpeciesConditions.Context
	local ctx: any = table.clone(base)
	ctx.area = GreatIce.AREA
	return ctx :: SpeciesConditions.Context
end

-- One reward pet: a Core class roll in the Scar with the tiers below FLOOR resting (never drawn), the
-- species' conditions applied with `ctx` (GreatIceLogic.context) and never a tier below FLOOR, then the
-- Radiant look. No Spark grade here (Systems/GreatIce draws one from its own stream). R35: no rest.
function GreatIceLogic.roll(rng: Random, ctx: SpeciesConditions.Context): IceLogic.Roll
	local opts: IceLogic.RollOptions = { resting = GreatIceLogic.BELOW }
	local r = IceLogic.rollClass(GreatIce.ZONE, GreatIce.CLASS, rng, nil, opts)
	r = SpeciesConditions.apply(r, GreatIce.ZONE, GreatIce.CLASS, rng, ctx, GreatIceLogic.BELOW)
	local out = table.clone(r)
	out.va = GreatIce.VARIANT
	out.cls = GreatIce.CLASS
	out.stars = 1
	return out
end

-- Whether a roll is a valid reward (tests): the floor, a Scar species, the Radiant look.
function GreatIceLogic.isReward(r: IceLogic.Roll): boolean
	local rarity = Rarities.byId[r.rarity]
	local sp = Pets.byId[r.sp]
	return rarity ~= nil
		and rarity.tier >= FLOOR_TIER
		and sp ~= nil
		and sp.biome == GreatIce.ZONE
		and r.va == GreatIce.VARIANT
end

-- Data ---------------------------------------------------------------------------------------------------

-- Repairs the Great Ice fields of a stored profile (§5 rev 147; additive, no version bump): `greatIce` a
-- table with a whole `day` >= 0 (else 0) and a whole `n` in 0..CAP (clamped); `stats.greatIce` a whole
-- number >= 0. Missing fields are left for the template fill. Returns the repaired field names.
function GreatIceLogic.sanitize(data: any): { string }
	local repaired: { string } = {}
	if type(data) ~= "table" then
		return repaired
	end
	local g = data.greatIce
	if g ~= nil then
		if type(g) ~= "table" then
			data.greatIce = { day = 0, n = 0 }
			table.insert(repaired, "greatIce")
		else
			if g.day ~= nil and not (whole(g.day) and g.day >= 0) then
				g.day = 0
				table.insert(repaired, "greatIce.day")
			end
			if g.n ~= nil and not (whole(g.n) and g.n >= 0 and g.n <= GreatIce.CAP) then
				g.n = if finite(g.n) then math.clamp(math.floor(g.n), 0, GreatIce.CAP) else 0
				table.insert(repaired, "greatIce.n")
			end
		end
	end
	local stats = data.stats
	if type(stats) == "table" then
		local v = stats.greatIce
		if v ~= nil and not (whole(v) and v >= 0) then
			stats.greatIce = if finite(v) and v > 0 then math.floor(v) else 0
			table.insert(repaired, "stats.greatIce")
		end
	end
	return repaired
end

-- Whether a profile's Heartwood is open (the eligibility's first rule).
function GreatIceLogic.open(profile: any): boolean
	return type(profile) == "table" and HeartwoodLogic.isOpen(profile.areas)
end

return GreatIceLogic
