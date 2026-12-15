--!strict
-- Core Ice event rules (GAME_SPEC R12, §4 CoreIce, R35 Core Ice; spec rev 93; COR-01). Pure: the clock,
-- the block's look, the per-contributor reward and the one-rare-reward rule. Systems/CoreIce runs them.
--
-- Spec rev 147 (COR-02, owner: "Core Ice лишити, але поправити", keep it but fix it): a 20 s
-- announcement (LEAD), strength by the players in the court at the rise and 3 phases (STRENGTH, the
-- shared rule in Logic/EventIceLogic), the contributor rule and Coins by share (EventIceLogic, through
-- CoThawLogic.shareContributor), Core Warmth (WARMTH x the melt for WARMTH_SECONDS after a reward;
-- Config/Modifiers `coreWarmth`) and the Core Ice titles' counter (`nextTitle`).
--
-- Spec rev 156 (owner 2026-12-09, the Core Ice rebalance):
-- * Clock: every 15 min (EVERY 900, was 420), the first 5 min after the server starts (FIRST 300, was 120).
-- * Reward table: the pet's rarity from TABLE (Uncommon 52 %, Rare 37 %, Epic 10.5 %, Legendary 0.5 %,
--   nothing rarer; was the best zone's Titan table), the species from the best zone (`roll`).
-- * Cooldown: one reward per account per COOLDOWN of event clock (`ready`, `restLeft`), stamped in the
--   profile (`coreIce.rise`, the os.time() of the rewarded event's rise; `sanitize`).
-- (The reference pace, rev 156 item 2, is Logic/EventIceLogic.tracerPace.)

local Biomes = require(script.Parent.Parent.Config.Biomes)
local Pets = require(script.Parent.Parent.Config.Pets)
local Rarities = require(script.Parent.Parent.Config.Rarities)
local Titles = require(script.Parent.Parent.Config.Titles)
local IceLogic = require(script.Parent.IceLogic)
local EventIceLogic = require(script.Parent.EventIceLogic)

local CoreIceLogic = {}

-- Rev 156: the first Core Ice 5 min after the server starts (was 2 min), then every 15 min (was 7). The
-- per-account cooldown (COOLDOWN) bounds rewards whatever the server's clock, so a fresh server's early
-- first event is no exploit.
CoreIceLogic.FIRST = 300 -- seconds after server start the first Core Ice appears (R12)
CoreIceLogic.EVERY = 900 -- seconds between two rises (R12: every 15 min)
CoreIceLogic.FADE = 180 -- seconds unclaimed (no progress by anyone) before it fades (R12)
CoreIceLogic.THAW_LIMIT = 300 -- seconds from the first server-confirmed melt
CoreIceLogic.CLASS = "core"
-- The rarity the block's lines are drawn for (R3 §3 Core class, the Core class's most common rarity).
-- Rewards are rolled per contributor; the block shows no pet and no rarity (rev 93).
CoreIceLogic.RARITY = "epic"
-- The block's biome id: not a zone, so its seams use every built style (the lobby: arc, zigzag,
-- jagged, bolt; IceLogic.traceRules of an unknown id), and no zone unlock applies.
CoreIceLogic.LOBBY = "lobby"
CoreIceLogic.INCOME_SECONDS = 180 -- reward Coins: 3 min of the contributor's exhibit income
CoreIceLogic.MIN_BASES = 200 -- at least this many x their best zone's base income
CoreIceLogic.RARE_TIER = 5 -- Legendary: an event gives at most one reward of this tier or rarer (R35)
CoreIceLogic.REROLLS = 64

-- Rev 147 (COR-02) ------------------------------------------------------------------------------------
CoreIceLogic.LEAD = 20 -- seconds of announcement before the rise (CoreIceSoon, the toast, chip "Soon")
CoreIceLogic.COURT = 28 -- studs round HubLayout.CORE_CENTER (horizontal): the players n counts at the rise
-- The block is a cube of this edge (studs), so both side faces have the scale (1, 1) and the lobby's
-- layout metric (Config/Trace SEAM_METRIC.lobby) holds on every face. Was a stand-in roll's block made
-- square (about 13 x 9 x 13).
CoreIceLogic.SIZE = 11
-- Strength (R12 rev 147): 75 x n^0.85 player-seconds at the reference rate, 3 layers of n + 3 lines.
-- IceLogic.crowdedEvent packs higher initial counts without changing
-- the production seven-line start or the contribution-based pace.
CoreIceLogic.LINES_SPEC_MAX = 19
CoreIceLogic.STRENGTH = { w1 = 75, exp = 0.85, plus = 3, lo = 7, hi = 19, layers = 3 } :: EventIceLogic.Strength
CoreIceLogic.PROGRESS_RATE = 4 -- CoreIceProgress changes at most this many times a second
-- Core Warmth (R12 rev 147 (f), R14): every rewarded contributor melts x WARMTH faster on every block for
-- WARMTH_SECONDS from the latest reward (refreshed, never stacked), session only, never sold. The
-- multiplier lives in Config/Modifiers `coreWarmth` (the same number; tests/CoreIce.spec checks it).
CoreIceLogic.WARMTH = 1.2
CoreIceLogic.WARMTH_SECONDS = 300

-- Rev 156 (owner 2026-12-09: "Legendary at most 0.5 %, nothing rarer") ------------------------------------
-- The reward pet's rarity table in percent (sums to 100); the species comes from the contributor's best
-- zone. Tiers a zone has no species of drop out and the rest keep their ratios (every release zone has
-- all four: tests/Cor03.spec).
CoreIceLogic.TABLE = table.freeze({ uncommon = 52, rare = 37, epic = 10.5, legendary = 0.5 }) :: { [string]: number }
-- The class whose size range and species rule a reward pet takes (any size class, as the Titan roll did).
CoreIceLogic.ROLL_CLASS = "titan"
-- The per-account cooldown (owner: one reward per 15 min, no server hopping): a reward needs the event's
-- rise at least COOLDOWN - GRACE seconds (os.time) after the rise of the account's last rewarded Core
-- Ice. GRACE covers the clock's whole seconds, so a player who stays in one server is never refused
-- (rises there are EVERY apart).
CoreIceLogic.COOLDOWN = 900
CoreIceLogic.GRACE = 5

-- When the next Core Ice appears (server clock seconds since start): FIRST, then EVERY after the last
-- one appeared.
function CoreIceLogic.nextAt(lastSpawn: number?): number
	return if lastSpawn then lastSpawn + CoreIceLogic.EVERY else CoreIceLogic.FIRST
end

-- Whether a live Core Ice fades: FADE seconds after it appeared or after the last progress on it.
function CoreIceLogic.fades(lastActivity: number, now: number): boolean
	return now - lastActivity >= CoreIceLogic.FADE
end

-- The contributor's best unlocked zone (the furthest of the chain they own), the starter zone at least.
function CoreIceLogic.bestZone(zones: { [string]: boolean }?): string
	local best = Biomes.starter.id
	if zones then
		for _, b in Biomes.list do
			if zones[b.id] == true then
				best = b.id
			end
		end
	end
	return best
end

-- Reward Coins (§4 CoreIce): 3 min of the contributor's exhibit income per second, at least MIN_BASES x
-- the best zone's base income x their coin multiplier; whole Coins.
function CoreIceLogic.coins(incomePerSec: number, bestZone: string, coinMult: number): number
	local ips = if incomePerSec == incomePerSec and incomePerSec > 0 then incomePerSec else 0
	local b = Biomes.byId[bestZone] or Biomes.starter
	local floor = CoreIceLogic.MIN_BASES * b.rules.income * math.max(coinMult, 1)
	local v = math.max(ips * CoreIceLogic.INCOME_SECONDS, floor)
	return if v == math.huge or v ~= v then 0 else math.floor(v)
end

-- Whether a roll's rarity is Legendary or rarer.
function CoreIceLogic.isRare(rarity: string): boolean
	local r = Rarities.byId[rarity]
	return r ~= nil and r.tier >= CoreIceLogic.RARE_TIER
end

-- Rev 156: the reward table's weights in `zone`: TABLE without the tiers the zone has no species of (as
-- IceLogic.classWeights leaves them out). Empty only for a zone without any of the four tiers.
function CoreIceLogic.weights(zone: string): { [string]: number }
	local byR = Pets.byBiomeRarity[zone] or {}
	local out: { [string]: number } = {}
	for id, w in CoreIceLogic.TABLE do
		local list = byR[id]
		if w > 0 and list and #list > 0 then
			out[id] = w
		end
	end
	return out
end

-- The tiers a reward may never take (rev 156): the lobby's `resting` ones (R35) and every tier outside
-- TABLE (Common, Mythic and rarer), so neither a tier fallback (IceLogic.fitTier) nor the species
-- conditions' replacement (SpeciesConditions.apply, Systems/CoreIce) leaves the table.
function CoreIceLogic.closed(resting: { [string]: boolean }?): { [string]: boolean }
	local out: { [string]: boolean } = {}
	for _, r in Rarities.list do
		if not CoreIceLogic.TABLE[r.id] or (resting and resting[r.id]) then
			out[r.id] = true
		end
	end
	return out
end

-- One weighted draw over `weights` in tier order (Common first), so a seed always gives the same tier.
local function drawTier(weights: { [string]: number }, rng: Random): string?
	local total = 0
	for _, r in Rarities.list do
		total += weights[r.id] or 0
	end
	if total <= 0 then
		return nil
	end
	local x = rng:NextNumber() * total
	local last: string? = nil
	for _, r in Rarities.list do
		local w = weights[r.id] or 0
		if w > 0 then
			last = r.id
			x -= w
			if x <= 0 then
				return r.id
			end
		end
	end
	return last
end

-- Rev 156: one reward pet from the table in the contributor's best zone `zone` (replaces the Titan-table
-- roll). R35 as IceLogic.rollClass: a draw on a `resting` tier is drawn again from the open tiers (their
-- own ratios); a tier without a species the class may hold moves to the nearest that has one
-- (IceLogic.fitTier). The species is uniform among the tier's species of the zone (ROLL_CLASS holds
-- every size class), the size from ROLL_CLASS's range, the variant the usual roll. The Spark grade and
-- the night/Aurora conditions are the caller's (Systems/CoreIce), as for the Titan roll. Returns the
-- roll and the resting tier a draw was moved off (analytics), or nil.
function CoreIceLogic.roll(zone: string, rng: Random, resting: { [string]: boolean }?): (IceLogic.Roll, string?)
	local weights = CoreIceLogic.weights(zone)
	local closed = CoreIceLogic.closed(resting)
	local rolled = drawTier(weights, rng)
	assert(rolled, `Core Ice table has no tier in {zone}`)
	local rested: string? = nil
	if closed[rolled] then
		rested = rolled
		local open: { [string]: number } = {}
		for id, w in weights do
			if not closed[id] then
				open[id] = w
			end
		end
		rolled = drawTier(open, rng) or rolled
	end
	local rarity = IceLogic.fitTier(zone, CoreIceLogic.ROLL_CLASS, rolled :: string, closed)
	assert(rarity, `Core Ice table holds no species of {zone}`)
	local list = IceLogic.allowed(zone, rarity, CoreIceLogic.ROLL_CLASS)
	local sp = list[rng:NextInteger(1, #list)]
	return {
		sp = sp.id,
		rarity = rarity,
		sz = IceLogic.rollSize(CoreIceLogic.ROLL_CLASS, rng),
		va = IceLogic.rollVariant(rng),
		cls = CoreIceLogic.ROLL_CLASS,
	},
		rested
end

-- The chance of each tier of a reward in `zone` with nothing resting (sums to 1; the report and the specs).
function CoreIceLogic.odds(zone: string): { [string]: number }
	local weights = CoreIceLogic.weights(zone)
	local total = 0
	for _, w in weights do
		total += w
	end
	local out: { [string]: number } = {}
	for id, w in weights do
		out[id] = w / total
	end
	return out
end

-- Rev 156: the per-account cooldown. `last` is the profile's `coreIce.rise` (os.time() of the rise of the
-- last rewarded Core Ice, 0 or nothing: never), `rise` this event's. Ready when never rewarded or when
-- this rise is at least COOLDOWN - GRACE after the last one (an earlier rise, as after a rejoin into an
-- older event, is not ready).
local function stamp(v: any): number
	return if type(v) == "number" and v == v and v > 0 and v < math.huge then v else 0
end

function CoreIceLogic.ready(last: any, rise: number): boolean
	local l = stamp(last)
	if l <= 0 then
		return true
	end
	return rise - l >= CoreIceLogic.COOLDOWN - CoreIceLogic.GRACE
end

-- Seconds of cooldown left at this event's rise (0 when ready; analytics `CoreIceRested`), whole.
function CoreIceLogic.restLeft(last: any, rise: number): number
	if CoreIceLogic.ready(last, rise) then
		return 0
	end
	return math.max(0, math.ceil(stamp(last) + CoreIceLogic.COOLDOWN - CoreIceLogic.GRACE - rise))
end

-- Migrate.sanitize (rev 156): `coreIce` is a table and `coreIce.rise` a whole number in 0..now (a stamp
-- from the future, a clock fault, becomes now: the cooldown then lasts one COOLDOWN at most). A missing
-- table is left for the migration and the template fill. Returns the repaired field names.
function CoreIceLogic.sanitize(data: any, now: number): { string }
	local repaired: { string } = {}
	if type(data) ~= "table" or data.coreIce == nil then
		return repaired
	end
	local c = data.coreIce
	if type(c) ~= "table" then
		data.coreIce = { rise = 0 }
		table.insert(repaired, "coreIce")
		return repaired
	end
	local r = c.rise
	if r == nil then
		c.rise = 0 -- a stamp never written: ready (the template's value)
		return repaired
	end
	local fine = type(r) == "number" and r == r and r >= 0 and r < math.huge and math.floor(r) == r
	if not fine then
		c.rise = 0
		table.insert(repaired, "coreIce.rise")
	elseif fine and type(now) == "number" and now == now and now > 0 and r > now then
		c.rise = math.floor(now)
		table.insert(repaired, "coreIce.rise")
	end
	return repaired
end

-- One contributor's pet roll (R35 Core Ice): `roll()` draws from the reward table (rev 156; was their best
-- zone's Titan table). When a rare reward was already given this event, or the lobby rests (`closed`), a
-- Legendary-or-rarer draw is drawn again, so the roll falls to the table's open tiers in their own
-- proportions. Returns the roll and whether it is rare (it closes the event's rare reward).
function CoreIceLogic.pick<R>(roll: () -> R, rarityOf: (R) -> string, closed: boolean): (R, boolean)
	local r = roll()
	if not closed then
		return r, CoreIceLogic.isRare(rarityOf(r))
	end
	for _ = 1, CoreIceLogic.REROLLS do
		if not CoreIceLogic.isRare(rarityOf(r)) then
			return r, false
		end
		r = roll()
	end
	return r, CoreIceLogic.isRare(rarityOf(r))
end

-- Contributors in a random order (R35: rolled in a random order), Fisher-Yates with the caller's Random.
function CoreIceLogic.shuffle<T>(list: { T }, rng: Random): { T }
	local out = table.clone(list)
	for i = #out, 2, -1 do
		local j = rng:NextInteger(1, i)
		out[i], out[j] = out[j], out[i]
	end
	return out
end

-- Replication can deliver live=false and progress=1 in the same frame.
-- Keep the completed track visible for the players who saw this event.
-- A later join also sees progress=1, so it cannot act as a pulse on its own.
export type ChipState = { seen: boolean, untilAt: number }

function CoreIceLogic.completedChip(state: ChipState, now: number, live: boolean, soon: boolean, progress: any): boolean
	if live or soon then
		state.seen, state.untilAt = live, 0
	elseif state.seen and progress == 1 then
		state.seen, state.untilAt = false, now + 1.25
	end
	return now < state.untilAt
end

-- Text for the HUD chip (§8): the time until the next Core Ice ("m:ss"), or nil while one is live.
function CoreIceLogic.countdown(seconds: number): string
	local s = math.max(0, math.ceil(seconds))
	return string.format("%d:%02d", s // 60, s % 60)
end

-- Rev 147 (COR-02) ------------------------------------------------------------------------------------

-- When the announcement of the next Core Ice starts (server clock seconds since start): LEAD before it.
function CoreIceLogic.soonAt(lastSpawn: number?): number
	return CoreIceLogic.nextAt(lastSpawn) - CoreIceLogic.LEAD
end

-- The block's plan for n players at the rise (or after a burst): work, lines per layer, counts.
function CoreIceLogic.plan(n: number): EventIceLogic.Plan
	return EventIceLogic.plan(CoreIceLogic.STRENGTH, n)
end

-- The melt factor of a Core Ice block whose layout melts in `dwell` player-seconds at the reference
-- rate, set for n players (Systems/Ice thawFactor; EventIceLogic.factor).
function CoreIceLogic.factor(dwell: number, n: number): number
	local s = CoreIceLogic.STRENGTH
	return EventIceLogic.factor(dwell, EventIceLogic.work(n, s.w1, s.exp))
end

-- How many of `points` stand in the court: within COURT studs of `centre`, measured flat. At least 1
-- (the block is set for one player when nobody stands there).
function CoreIceLogic.inCourt(points: { Vector3 }, centre: Vector3): number
	local n = 0
	for _, p in points do
		local dx, dz = p.X - centre.X, p.Z - centre.Z
		if dx * dx + dz * dz <= CoreIceLogic.COURT * CoreIceLogic.COURT then
			n += 1
		end
	end
	return math.max(1, n)
end

-- A contributor's Coins (R12 rev 147 (e)): the rev 93 amount x clamp(share x n, 0.5, 1.5), whole.
function CoreIceLogic.shareCoins(amount: number, share: number, n: number): number
	return EventIceLogic.coins(amount, share, n)
end

-- Core Warmth's end after a reward at `now` (refreshed from now, never added to the time left).
function CoreIceLogic.warmthUntil(now: number): number
	return now + CoreIceLogic.WARMTH_SECONDS
end

-- The melt multiplier Core Warmth gives at `now` with its end `untilAt` (1 when none or over).
function CoreIceLogic.warmth(untilAt: number?, now: number): number
	return if type(untilAt) == "number" and now < untilAt then CoreIceLogic.WARMTH else 1
end

-- The Core Ice titles' counter (owner 2026-12-08: "both" Core Warmth and a cosmetic counter toward a
-- title): the next Core Ice title a player with `cores` rewards has not reached, and its count. nil
-- once every one is reached.
function CoreIceLogic.nextTitle(cores: number): (string?, number?)
	local best: Titles.Title? = nil
	for _, t in Titles.list do
		if t.rule.kind == "cores" and t.rule.count > cores and Titles.isLive(t) then
			if not best or t.rule.count < best.rule.count then
				best = t
			end
		end
	end
	if best then
		return best.id, best.rule.count
	end
	return nil, nil
end

return CoreIceLogic
