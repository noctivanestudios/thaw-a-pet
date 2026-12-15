--!strict
-- Stat modifiers (GAME_SPEC §4 Extension seams, ARC-01). Every multiplier or bonus the game applies
-- to a player stat is one entry here; Logic/StatLogic.compute applies the entries whose `when` flag
-- is set for that player. Passes and timed boosts are flags today (Systems/Perks.get); weather,
-- biome rules, titles or pet abilities add their own flags and entries later (e.g. when =
-- "weather:warmFront") without touching the systems that read the stat.
--
-- compute(stat) = clamp((base + sum of `add`) x product of `mult`, floor, cap)
--
-- The thaw stats (rev 66, rev 69; Config/Trace, Logic/ThawAssist): "lineWidth" (rev 69: the line width
-- multiplier, base 1 / Beam Width's speed, EconomyLogic.lineWidth; a narrower line needs less time on
-- each spot), "requiredPaths" (seams added to / removed from every layer, base 0), "pathComplexity"
-- (1 = the seams as generated, lower straightens them) and "initialProgress" (share of every seam
-- melted when a reservation starts, base 0). Rev 69 removed "tolerance" (the rev 66 corridor): nothing
-- widens the contact with a line (owner: thaw only right where the beam is).

local Economy = require(script.Parent.Economy)
local Trace = require(script.Parent.Trace)
local VENTS = (require(script.Parent.EconomyData) :: any).vents -- ZON-06 warm vents, at the end

export type Stat =
	"thawSpeed"
	| "lineWidth"
	| "coinMult"
	| "incomeBoost"
	| "slots"
	| "walkSpeed"
	| "requiredPaths"
	| "pathComplexity"
	| "initialProgress"
	-- Pet meta (rev 55: R36 talents, R37 huddles, R38 follower skills; Logic/BonusLogic). Only the
	-- server's pet bonus entries (flags `bonus`, Systems/Perks.get) use them today:
	| "catchCoins" -- catch (and R31 helper) Coins, applied after the x6 coin multiplier cap (base 1)
	| "ringRate" -- the R19 ring fill rate (base 1, a multiplier)
	| "netRadius" -- the R19 net radius in studs (base CatchLogic.netRadius)
	| "ringDrain" -- the R19 ring drain per second outside the net (base CatchLogic.DRAIN)
	| "ringGrace" -- seconds outside the net before the ring drains (base CatchLogic.DRAIN_DELAY)
	| "collectorSeconds" -- the R8 collector cap in seconds of income (base Economy.COLLECTOR_CAP_SECONDS)

export type Modifier = {
	id: string, -- stable, unique
	stat: Stat,
	source: string, -- "pass" | "boost" | "event" | "weather" | "biome" | "ability" | "test" ...
	when: string, -- flag that must be true in the player's flags, or "always"
	mult: number?,
	add: number?,
}

local Modifiers = {}

Modifiers.caps = {
	thawSpeed = Economy.SPEED_CAP,
	coinMult = Economy.COIN_MULT_CAP,
	slots = Economy.MAX_SLOTS,
	lineWidth = 1, -- nothing widens a line
	pathComplexity = 1,
	initialProgress = Trace.INITIAL_CAP,
} :: { [string]: number }

-- Lower bounds, applied after the cap's min (StatLogic.compute).
Modifiers.floors = {
	lineWidth = Trace.WIDTH_FLOOR,
	pathComplexity = Trace.COMPLEXITY_MIN,
	initialProgress = 0,
} :: { [string]: number }

Modifiers.list = {
	-- GAME_SPEC R14, §10 passes and boosts (numbers unchanged from EconomyLogic before ARC-01).
	-- Wide Beam (rev 69, reversible coordinator decision; not on sale): lines 1 / 1.4 as wide, the same
	-- x1.4 on the thaw time as rev 68's "Faster thawing x1.4", speed-like (it never widens the contact or
	-- the beam's spot, so chaos gains nothing from it). Rev 68's wideBeam.speed and rev 66's
	-- wideBeam.tolerance are gone.
	{ id = "wideBeam.width", stat = "lineWidth", source = "pass", when = "wideBeam", mult = 1 / 1.4 },
	{ id = "doubleHeat", stat = "thawSpeed", source = "pass", when = "doubleHeat", mult = 2 },
	{ id = "heatRush", stat = "thawSpeed", source = "boost", when = "heatRush", mult = 2 },
	{ id = "doubleCoins", stat = "coinMult", source = "pass", when = "doubleCoins", mult = 2 },
	{ id = "festival", stat = "coinMult", source = "event", when = "festival", mult = 2 },
	-- exhibit income only, applied after the coin multiplier cap (EconomyLogic.incomeMult)
	{ id = "incomeRush", stat = "incomeBoost", source = "boost", when = "incomeRush", mult = 2 },
	{ id = "exhibitPlus", stat = "slots", source = "pass", when = "exhibitPlus", add = Economy.PASS_SLOTS },
	{ id = "vip.slots", stat = "slots", source = "pass", when = "vip", add = Economy.VIP_SLOTS },
	-- Rev 69 reference synergy kit (owner: "the width shrinks with upgrades, synergies and pet
	-- abilities"; the time targets assume a fully upgraded zone 8 player with matching synergies). §3's
	-- Thaw speed huddles, talents and skills narrow the lines by 1 / (1 + bonus). Nothing sets these
	-- flags until HDL-01 and SKL-01 are built; tools/sim/trace_sim.luau sets them for the time targets.
	-- Owl Parliament (huddle 17, Thaw speed +24 %) and Hearth (follower skill, +15 % at its cap).
	{ id = "kit.owlParliament", stat = "lineWidth", source = "huddle", when = "huddle:owlParliament", mult = 1 / 1.24 },
	{ id = "kit.hearth", stat = "lineWidth", source = "skill", when = "skill:hearth", mult = 1 / 1.15 },
	-- ZON-06 (R30, rev 39): a warm block (a Forge vent within 14 studs) x1.2, inside the thawSpeed cap
	-- (R14 x40). Systems/Vents.flags sets `warm` for the block being thawed (Systems/Ice.speedFor);
	-- numbers EconomyData vents. Spec rev 106 (OVH-02): the Overdrive entry is gone; the power modes'
	-- melt speed is applied per trace report by Logic/PowerLogic.meltSpeed, inside the same cap.
	{ id = "warmVent", stat = "thawSpeed", source = "biome", when = "warm", mult = VENTS.mult },
	-- COR-02 (R12 rev 147 (f), R14): Core Warmth, x1.2 on the melt of every block for 5 min after a Core
	-- Ice reward, inside the thawSpeed cap (R14 x40). Only Systems/Perks sets the flag, from the
	-- session-only end time Systems/CoreIce gives a rewarded contributor; never sold, saved or granted by
	-- anything else. The number is CoreIceLogic.WARMTH (tests/CoreIce.spec checks they agree).
	{ id = "coreWarmth", stat = "thawSpeed", source = "event", when = "coreWarmth", mult = 1.2 },
} :: { Modifier }

return Modifiers
