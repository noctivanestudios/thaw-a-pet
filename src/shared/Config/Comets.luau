--!strict
-- Comet blocks (GAME_SPEC §11 Social and retention, SOC-02; R35 comet obedience). Systems/Comets drops
-- one shared comet block now and then into a zone that someone on the server has unlocked; every
-- client sees it fall and land (rev 110) and gets one announcement (a toast); the first valid trace
-- reserves it (R5) like any shared block; unclaimed, it fades after FADE seconds. Its prize is rolled
-- like a zone refill (RareRest.roll: the rare rest, the weather's variant chance, species conditions)
-- with the comet's own odds (rev 110, below) and pays as the economy source `Comet`.

local Comets = {}

-- Seconds between comets, uniform in this range ("every few minutes"); counted from the last comet's
-- end (claimed or faded), so at most one comet is out at a time.
Comets.EVERY = { 240, 360 }

-- Seconds before trying again when nobody is on the server or no place was free.
Comets.RETRY = 20

-- An unclaimed comet fades this many seconds after it lands; a reserved one stays while its
-- reservation holds and fades once released unclaimed.
Comets.FADE = 180

-- The comet's block class: the first of these the zone holds (IceLogic.classWeights).
Comets.CLASSES = { "large", "medium", "small" }

-- The comet's prize (rev 110, owner 2026-12-05 "Обидва": a better pet and a comet-only variant).
-- * Odds one tier up: the class's tier weights move SHIFT tiers up (Common's weight goes to Uncommon,
--   ..., the top tier keeps its own), then every tier below FLOOR gives its weight to FLOOR. Tiers the
--   zone has no species of drop out, as in IceLogic.classWeights.
-- * R35 still holds: a resting tier weighs 0 and the roll is drawn again from the open comet tiers (the
--   same rule as a refill); the tier fallback (IceLogic.fitTier) never picks a resting tier or one below
--   FLOOR. While every Legendary-or-rarer tier rests, a Large comet is Rare or Epic.
-- * Starfall: EconomyData `variants` (source "comet", chance per comet pet; IceLogic.rollCometVariant).
Comets.SHIFT = 1
Comets.FLOOR = "rare"

-- The fall (rev 110, owner 2026-12-05: "the comet has to be seen falling, with a characteristic BOOM").
-- The server picks the place and the sky point, tells every client the server time of the impact and
-- spawns the block at that time (nothing to claim before). Logic/CometFallLogic draws from these.
Comets.FALL = 2.6 -- seconds from the first sight to the impact
Comets.SKY = {
	height = 380, -- studs above the impact point where the head appears (in view from the zone for over 1 s)
	reach = { 200, 300 }, -- studs sideways from the impact (random azimuth): a long slant across the sky
	ease = 1.4, -- the head speeds up as it falls: the fraction of the path at time fraction t is t ^ ease
}

return Comets
