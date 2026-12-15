--!strict
-- Rare rest tiers and switches (GAME_SPEC R35, §3 Rare rest, §4 Rare rest; RAR-01). The rest lengths
-- are numbers in EconomyData.json `rare` (minutes: `sharedMinutes`, `own[tier]`, `startShared`), read by
-- Logic/RareLogic; this module names the tiers that rest and how the rest is shown.
--
-- Per server and zone: one shared clock for every tier listed here, plus an own clock for every tier
-- with an `own` range in EconomyData (Mythic to Divine). Legendary uses the shared clock only.

local RareWindows = {}

-- The Legendary-or-rarer tiers, lowest first (Config/Rarities ids). Each rests on the shared clock;
-- those with an EconomyData `own` range also on their own clock.
RareWindows.TIERS = { "legendary", "mythic", "celestial", "transcendent", "divine" }

-- Rolls that fell to an open tier are summed per zone and tier and logged once per this many seconds
-- (analytics `RareRested`, §12).
RareWindows.RESTED_EVERY = 600

-- The beacon over a Legendary-or-rarer shared block (§8, R35): a column of light in the rarity colour,
-- seen by every player in the block's zone, with no text. At most MAX drawn (nearest first); Low
-- effects draws a static column (no taper, no breathing).
-- Studio round 5: gold drawn additively at Brightness 2 read near-white and about 3 px wide on a phone
-- at 150-188 studs. The column is now drawn in its true colour (normal blending, Brightness 1: no
-- channel clips, nothing blooms) inside a darker rim of the same hue that outlines it against a bright
-- sky, and far off it widens so it never looks thinner than `minAngle` (RareLogic.beaconLook).
RareWindows.BEACON = {
	max = 3,
	height = 60, -- studs of light over the block's top (§8: "about 60 studs tall")
	width = 2.6, -- studs at the base, near (the top is `taper` of it)
	lowWidth = 0.6, -- studs, near, with Low effects
	tick = 0.25, -- seconds between beacon updates
	minAngle = 0.04, -- full base, about 11 px at 375 px tall and FOV 70
	lowMinAngle = 0.03, -- retain the 8 px phone floor on the straight Low column
	taper = 0.8, -- the top's share of the base width (full effects)
	rimScale = 1.5, -- the rim beam's width over the core's
	rimShade = 0.55, -- the rim is the column's colour this far towards black
	brightness = 1, -- the core's Brightness (above 1 the colour clips towards white and blooms)
	beams = 2, -- per beacon (core and rim), with or without Low effects
}

-- Comet blocks (SOC-02) carry the same column, in this colour unless their prize is Legendary or rarer
-- (then the rarity colour): the server-wide announcement names the zone, the column shows the spot.
RareWindows.COMET_COLOR = Color3.fromHex("#BFEFFF")

return RareWindows
