--!strict
-- Shared event ice rules (GAME_SPEC R12 rev 147, R47, §4 CoreIce and Great Ice; COR-02). Pure, no
-- services: the strength of a block that many players melt together, its phases and the contribution
-- shares. Logic/CoreIceLogic (the lobby's Core Ice) and the Great Ice (SCAR-06) read it; neither changes
-- it. Each event passes its own numbers (`Strength`).
--
-- * Strength. n = the players the block is set for (at least 1). Its work is w1 x n^exp player-seconds
--   of melt at the reference rate (melt speed 1, line width 1), in `layers` layers (phases) of
--   clamp(n + plus, lo, hi) lines each. An exponent under 1 makes a bigger group finish a little sooner
--   and melt a little less each.
-- * Phases. Begin at solo difficulty. Rescale remaining work only for recent, substantial melt
--   (EventPace), never for bystanders or a join. The melt of every line left is
--   w1 x n'^exp x its share of the total line length. A block traces at a melt factor (Systems/Ice
--   `thawFactor`: x the melt speed, so seconds per spot / factor) that turns its layout's own work at
--   the reference rate (`dwell`) into the strength's work: factor = dwell / work(n).
-- * Shares. A player's share is the line length it melted / the block's total line length. A
--   contributor closed a line or melted at least half a fair share, 1 / (2n) of the total, n the
--   participants at the end. Its Coins are the event's amount x clamp(share x n, 0.5, 1.5): a fair
--   share pays x1, twice a fair share x1.5, a closed line with little melt x0.5.
-- * Reference pace (spec rev 156, R12, owner 2026-12-09: "difficulty also scales with the participants'
--   strength"; rev 156 owner answer 3: the Great Ice too). On a reference-pace kind (Core Ice and the
--   Great Ice, `REFERENCE`) every tracer melts at the reference rate: the seconds per spot of the
--   block's own canon thaw (nominal Heat, speed 1, width 1, no ease) at the block's factor. The
--   player's own R14 rate (`rate`: speed factor inside the x40 cap, line width from 0.25, the
--   power-ratio ease up to P 1000) is divided out: every participant's seconds per spot are the
--   reference's, so everyone spends the same beam time, w1 x n^(exp - 1) s (Core Ice 75 x n^-0.15,
--   the Great Ice 165 x n^-0.1). Twin Beam (its spill on the next free line, TraceLogic `twin`) stays
--   on top, per tracer (owner answer 2: Twin Beam is not neutralised); spec rev 157: the power mode does
--   not, event ice is no-fail and melts in Normal (OverheatLogic.modeFor). Event ice has no brittle or shatter band (OverheatLogic.tool "core": always fair), and
--   its instant layers need a layer dwell under Trace.INSTANT_SECONDS, which the reference pace never
--   gives (tests/Cor03.spec, tests/GreatIce.spec).
-- * Spec rev 156 fixes (Studio batch B1, F1 and F4): a contributor melted something itself (a closed
--   line counts only with own melt), and the share Coins factor is read to 6 decimals so a full share's
--   float noise (0.9999999999) never costs a Coin.

local Trace = require(script.Parent.Parent.Config.Trace)
local IceLogic = require(script.Parent.IceLogic)
local TraceLogic = require(script.Parent.TraceLogic)
local ThawAssist = require(script.Parent.ThawAssist)

local EventIceLogic = {}

EventIceLogic.HALF_SHARE = 0.5 -- a contributor melted at least this many fair shares (or closed a line)
EventIceLogic.COIN_MIN = 0.5 -- the share Coins factor's range
EventIceLogic.COIN_MAX = 1.5
EventIceLogic.EPS = 1e-9

-- One event's strength numbers.
export type Strength = {
	w1: number, -- player-seconds of melt for one player (the reference rate)
	exp: number, -- the exponent on n
	plus: number, -- lines per layer = n + plus ...
	lo: number, -- ... at least lo ...
	hi: number, -- ... and at most hi
	layers: number, -- layers (phases)
}

-- The work one block set for n players holds.
export type Plan = { n: number, work: number, lines: number, counts: { number } }

-- SCAR-06 (R47, additive): the Systems/Ice block kinds that are shared event blocks (one shared melt,
-- no reserver, no Heat need, no crack for one player): Core Ice ("core") and the Great Ice ("great").
-- Systems/Ice and the client's trace and chip read this instead of comparing with "core".
EventIceLogic.KINDS = table.freeze({ core = true, great = true }) :: { [string]: boolean }

function EventIceLogic.isEventKind(kind: any): boolean
	return type(kind) == "string" and EventIceLogic.KINDS[kind] == true
end

local function finite(v: any): boolean
	return type(v) == "number" and v == v and v > -math.huge and v < math.huge
end

-- Spec rev 156 (R12, R47): the event kinds every tracer melts at the reference pace: Core Ice, and the
-- Great Ice by the owner's answer of 2026-12-09 (docs/notes/RADIANT-SCAR-147.md §8 "Rev 156"). The one
-- switch Systems/Ice (beginShared, startAttempt) and the client's prediction (BeamController) read.
EventIceLogic.REFERENCE = table.freeze({ core = true, great = true }) :: { [string]: boolean }

function EventIceLogic.referencePace(kind: any): boolean
	return type(kind) == "string" and EventIceLogic.REFERENCE[kind] == true
end

-- The power-ratio ease's cut of the seconds per spot at P = `ratio` (IceLogic.thaw's own factor:
-- (1 - EASE_DWELL x e) x (1 - EASE_LENGTH x e), e = ThawAssist.ease; 1 below EASE_FROM).
local function easeCut(ratio: number): number
	local e = math.clamp(ThawAssist.ease(1, if finite(ratio) then ratio else 0), 0, 1)
	return (1 - Trace.EASE_DWELL * e) * (1 - Trace.EASE_LENGTH * e)
end

-- A thaw's melt rate against `ref`'s (the same block and factor): ref's seconds per spot / own's, both
-- without R14's 0.6 s floor (it binds only at the block's own factor 1, not at an event's). Its parts are
-- the numbers the thaw used: the melt speed (Heat part x speed factor, the x40 cap), the narrowed line
-- width and the power-ratio ease. 1 for the reference player; a zone 8 kit is well over 10.
export type Pace = { need: number, melt: number, width: number, ratio: number }
function EventIceLogic.rate(own: Pace, ref: Pace): number
	local function spot(t: Pace): number
		if not (finite(t.melt) and t.melt > 0 and finite(t.width) and t.width > 0) then
			return math.huge
		end
		return t.width / t.melt * easeCut(t.ratio)
	end
	local o, r = spot(own), spot(ref)
	if o == math.huge or r == math.huge or o <= 0 then
		return 1
	end
	return r / o
end

-- The numbers a tracer's cursor melts at (Systems/Ice beginShared; the client's prediction does the
-- same from the reference inputs): the canon's (`ref`, the reference pace) on a reference-pace kind,
-- else the player's own thaw. Twin Beam is not a pace: the caller still passes it into the state.
function EventIceLogic.tracerPace(kind: any, own: Pace, ref: Pace): { need: number, melt: number, width: number }
	local t = if EventIceLogic.referencePace(kind) then ref else own
	return { need = t.need, melt = t.melt, width = t.width }
end

-- The R14 speed factor a tracer's state is set to (TraceLogic.setTool; the mode's melt is applied on it
-- inside the x40 cap): 1 at the reference pace, so every mode scales the same for everyone.
function EventIceLogic.tracerSpeed(kind: any, speed: number): number
	return if EventIceLogic.referencePace(kind) then 1 else speed
end

-- n as a player count: a whole number, at least 1 (NaN, inf and fractions are read safely).
function EventIceLogic.players(n: any): number
	if not finite(n) then
		return 1
	end
	return math.max(1, math.floor(n :: number))
end

-- Work in player-seconds at the reference rate: w1 x n^exp.
function EventIceLogic.work(n: number, w1: number, exp: number): number
	return w1 * EventIceLogic.players(n) ^ exp
end

-- Lines per layer: clamp(n + plus, lo, hi), a whole number.
function EventIceLogic.lines(n: number, plus: number, lo: number, hi: number): number
	return math.clamp(EventIceLogic.players(n) + plus, lo, math.max(lo, hi))
end

-- A block's plan for n players: its work, lines per layer and the per-layer counts (the layout's count
-- override, IceLogic.layout).
function EventIceLogic.plan(s: Strength, n: number): Plan
	local count = EventIceLogic.players(n)
	local lines = EventIceLogic.lines(count, s.plus, s.lo, s.hi)
	return {
		n = count,
		work = EventIceLogic.work(count, s.w1, s.exp),
		lines = lines,
		counts = table.create(math.max(1, s.layers), lines),
	}
end

-- A thaw's own work at the reference rate (player-seconds of melt; R14's dwell budget): its seconds of
-- contact per spot at melt speed 1 (`width`, computed at speed 1, width 1, factor 1) x its whole line
-- length / the spot's width (TraceLogic.layerDwell's rule). The time a block takes is this / the factor.
function EventIceLogic.dwell(thaw: IceLogic.Thaw): number
	local full = TraceLogic.screenLength(IceLogic.flat(thaw.layout), thaw.scale)
	return thaw.width * full / (2 * Trace.SPOT)
end

-- The melt factor that turns a layout whose whole melt takes `dwell` player-seconds at the reference
-- rate into `work` player-seconds (x the melt speed; under 1 is slower). 1 when either is not positive.
function EventIceLogic.factor(dwell: number, work: number): number
	if not (finite(dwell) and finite(work)) or dwell <= 0 or work <= 0 then
		return 1
	end
	return dwell / work
end

-- The work left after a burst at n' players: the strength's work for n' x the share of the total line
-- length still to melt (0..1). The block's factor becomes EventIceLogic.factor(dwell, work(n')): the
-- remaining lines then hold exactly this.
function EventIceLogic.remaining(s: Strength, n: number, left: number): number
	local share = if finite(left) then math.clamp(left, 0, 1) else 0
	return EventIceLogic.work(n, s.w1, s.exp) * share
end

-- A player's share of the block: melted length / total line length, 0..1.
function EventIceLogic.share(length: number, total: number): number
	if not (finite(length) and finite(total)) or total <= 0 or length <= 0 then
		return 0
	end
	return math.clamp(length / total, 0, 1)
end

-- The contributor rule: a closed line, or at least HALF_SHARE of a fair share (1 / n) of the total
-- line length, n the participants at the end. Rev 156 (Studio batch B1 F1): either way the player melted
-- some of it itself (`length` > 0); standing by, watching or a stray count earns nothing.
function EventIceLogic.contributor(lines: number, length: number, total: number, n: number): boolean
	if not (finite(length) and length > 0) then
		return false
	end
	if finite(lines) and lines >= 1 then
		return true
	end
	if not finite(total) or total <= 0 then
		return false
	end
	local need = total * EventIceLogic.HALF_SHARE / EventIceLogic.players(n)
	return length >= need - EventIceLogic.EPS * math.max(1, total)
end

-- The share Coins factor: clamp(share x n, COIN_MIN, COIN_MAX). Rev 156 (Studio batch B1 F4): share x n
-- is read to 6 decimals first, so a full share's float sum (0.9999999999 x n) pays x1, not a Coin short.
EventIceLogic.COIN_DECIMALS = 1e6
function EventIceLogic.coinFactor(share: number, n: number): number
	local s = if finite(share) then math.clamp(share, 0, 1) else 0
	local x = math.round(s * EventIceLogic.players(n) * EventIceLogic.COIN_DECIMALS) / EventIceLogic.COIN_DECIMALS
	return math.clamp(x, EventIceLogic.COIN_MIN, EventIceLogic.COIN_MAX)
end

-- Whole Coins of an event amount at a share: floor(amount x coinFactor), 0 for a bad amount.
function EventIceLogic.coins(amount: number, share: number, n: number): number
	if not finite(amount) or amount <= 0 then
		return 0
	end
	return math.floor(amount * EventIceLogic.coinFactor(share, n))
end

return EventIceLogic
