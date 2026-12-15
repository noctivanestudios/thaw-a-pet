--!strict
-- Reveal timing and effects by rarity tier (JUI-01; GAME_SPEC R6, §8 reveal card, §11; skill
-- roblox-fun-effects §3-4). The one table the reveal card plays from: every beat's length per tier,
-- what the burst draws, and the skip rule. Pure, so tests/Jui01.spec pins it offline.
--
-- Beats (in order): pop (the card pops in), charge (anticipation: the pet a dark shape, the rim
-- pulsing in the rarity colour), hold (a short freeze before the burst, tier 4+), burst (flash, ring,
-- rays, the pet in colour, the text in), show (everything readable), out (the card slides away).
-- The whole card, pop to out, lasts at most 1.6 s for a Common and 3.5 s for a Divine (JUI-01-AC1);
-- the length grows about 10 % a tier, far slower than the odds.
--
-- Skip (JUI-01, decision recorded in docs/notes/JUI-01.md): per species. The first pet of a species
-- (the server's isNew, the New! badge) plays in full; a species caught before is skippable. A press
-- before the show jumps to the show (the player always sees what they got), a press in the show
-- starts the out. Skipping is presentation only: the server granted the pet before the card opened.

local RevealTiming = {}

export type Beats = {
	pop: number,
	charge: number,
	hold: number,
	burst: number,
	show: number,
	out: number,
}

export type Marks = {
	charge: number, -- start of each beat, seconds after the card opens
	hold: number,
	burst: number,
	show: number,
	out: number,
	total: number, -- the card is gone
}

export type Fx = {
	ring: boolean, -- a ring grows from the pet at the burst
	flash: number, -- peak opacity of the white flash over the card (0: none)
	rays: number, -- rays behind the card at the burst (0: none)
	dim: number, -- peak opacity of the screen dim behind the card in the charge (0: none)
	stamp: boolean, -- the rarity line stamps in (scale down from big) at the burst
	shake: number, -- the card's jitter in the charge, px (0: none)
}

export type Phase = "pop" | "charge" | "hold" | "burst" | "show" | "out" | "done"

RevealTiming.COMMON_MAX = 1.6 -- JUI-01-AC1
RevealTiming.DIVINE_MAX = 3.5
-- Beats step per rendered frame and the card goes on the next frame after its out beat: on a 30 fps
-- phone a card runs up to about two frames past its table length, so the table keeps this margin.
RevealTiming.FRAME_SLACK = 0.1

local function beats(pop: number, charge: number, hold: number, burst: number, show: number, out: number): Beats
	return { pop = pop, charge = charge, hold = hold, burst = burst, show = show, out = out }
end

-- By rarity tier 1 (Common) .. 9 (Divine), Config/Rarities order.
RevealTiming.BEATS = {
	beats(0.2, 0, 0, 0, 1.1, 0.2), -- Common 1.5 s
	beats(0.2, 0, 0, 0.15, 1.1, 0.2), -- Uncommon 1.65 s
	beats(0.2, 0.25, 0, 0.25, 1.2, 0.2), -- Rare 2.1 s
	beats(0.2, 0.4, 0.1, 0.3, 1.25, 0.2), -- Epic 2.45 s
	beats(0.2, 0.5, 0.15, 0.3, 1.35, 0.2), -- Legendary 2.7 s
	beats(0.2, 0.6, 0.2, 0.3, 1.45, 0.2), -- Mythic 2.95 s
	beats(0.2, 0.7, 0.2, 0.3, 1.5, 0.2), -- Celestial 3.1 s
	beats(0.2, 0.8, 0.25, 0.3, 1.5, 0.2), -- Transcendent 3.25 s
	beats(0.2, 0.9, 0.25, 0.3, 1.5, 0.2), -- Divine 3.35 s
} :: { Beats }

local function fx(ring: boolean, flash: number, rays: number, dim: number, stamp: boolean, shake: number): Fx
	return { ring = ring, flash = flash, rays = rays, dim = dim, stamp = stamp, shake = shake }
end

-- What the burst draws by tier (skill §4: the flash grows from 0.14 to 0.5 with the tier, one flash
-- per reveal, only over the card, never a full-screen strobe).
RevealTiming.FX = {
	fx(false, 0, 0, 0, false, 0), -- Common: the card pops, nothing else
	fx(true, 0, 0, 0, false, 0),
	fx(true, 0.14, 0, 0, false, 1),
	fx(true, 0.2, 6, 0, false, 2),
	fx(true, 0.26, 8, 0, true, 3),
	fx(true, 0.33, 10, 0.35, true, 4),
	fx(true, 0.38, 12, 0.4, true, 4),
	fx(true, 0.44, 12, 0.45, true, 5),
	fx(true, 0.5, 14, 0.5, true, 6),
} :: { Fx }

local function clampTier(tier: number): number
	if type(tier) ~= "number" or tier ~= tier then
		return 1
	end
	return math.clamp(math.floor(tier), 1, #RevealTiming.BEATS)
end

function RevealTiming.beats(tier: number): Beats
	return RevealTiming.BEATS[clampTier(tier)]
end

-- Start of every beat and the end, seconds after the card opens.
function RevealTiming.marks(tier: number): Marks
	local b = RevealTiming.beats(tier)
	local charge = b.pop
	local hold = charge + b.charge
	local burst = hold + b.hold
	local show = burst + b.burst
	local out = show + b.show
	return { charge = charge, hold = hold, burst = burst, show = show, out = out, total = out + b.out }
end

-- The card's whole length, pop to gone.
function RevealTiming.total(tier: number): number
	return RevealTiming.marks(tier).total
end

-- The tier's effects; Low effects (or the system's reduced motion) keeps the ring and the stamp and
-- drops the flash, the rays, the dim and the jitter. The timing never changes with it.
function RevealTiming.fx(tier: number, low: boolean): Fx
	local f = RevealTiming.FX[clampTier(tier)]
	if not low then
		return f
	end
	return { ring = f.ring, flash = 0, rays = 0, dim = 0, stamp = f.stamp, shake = 0 }
end

-- Which beat runs `elapsed` seconds after the card opened.
function RevealTiming.phase(tier: number, elapsed: number): Phase
	local m = RevealTiming.marks(tier)
	if elapsed >= m.total then
		return "done"
	elseif elapsed >= m.out then
		return "out"
	elseif elapsed >= m.show then
		return "show"
	elseif elapsed >= m.burst then
		return "burst"
	elseif elapsed >= m.hold then
		return "hold"
	elseif elapsed >= m.charge then
		return "charge"
	end
	return "pop"
end

-- Rev 123 (owner: "when a card appears for a pet I have not caught before, don't start turning it
-- until it has fully appeared, with a small delay"; 2026-12-06 "still not fixed": 0.35 s read as no
-- delay): the model stands still through the pop, charge, hold and burst and TURN_DELAY s into the
-- show, then eases into its idle turn over TURN_EASE s (`turnFactor`). Every card, new species or not.
-- Returns the card clock at which the turn starts.
RevealTiming.TURN_DELAY = 0.6
RevealTiming.TURN_EASE = 0.5

function RevealTiming.turnStart(tier: number, _isNew: boolean?): number
	return RevealTiming.marks(tier).show + RevealTiming.TURN_DELAY
end

-- The share of the idle turn speed at card clock `elapsed` (0 before turnStart, easing to 1).
function RevealTiming.turnFactor(tier: number, elapsed: number): number
	local k = (elapsed - RevealTiming.turnStart(tier)) / RevealTiming.TURN_EASE
	if k <= 0 then
		return 0
	end
	k = math.min(k, 1)
	return k * k * (3 - 2 * k)
end

-- Per species: a species the player has caught before (not isNew) can be skipped.
function RevealTiming.skippable(isNew: boolean): boolean
	return isNew ~= true
end

-- The card's clock after a skip press at `elapsed`: unchanged when it cannot be skipped or is
-- already closing; before the show it jumps to the show; in the show it jumps to the out.
function RevealTiming.skip(tier: number, elapsed: number, skippable: boolean): number
	if not skippable then
		return elapsed
	end
	local m = RevealTiming.marks(tier)
	if elapsed < m.show then
		return m.show
	elseif elapsed < m.out then
		return m.out
	end
	return elapsed
end

return RevealTiming
