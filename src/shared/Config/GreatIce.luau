--!strict
-- Great Ice numbers (GAME_SPEC R47, §4 Great Ice; spec rev 147, SCAR-06). The Heartwood's chapter-end
-- event: one giant block rises in the court at the tree's roots after a hidden gap of occupied time,
-- announced 45 s before; its strength scales with the participants (3 phases the tree reacts to); an
-- eligible contributor gets a sleepy Legendary-or-rarer pet with the event-only Radiant look and Coins by
-- share. Pure data; the rules are Logic/GreatIceLogic, the server Systems/GreatIce, the client
-- Controllers/GreatIceController. The court's place is HeartwoodLayout.COURT (the only source).

local HeartwoodLayout = require(script.Parent.Parent.HeartwoodLayout)

local GreatIce = {}

GreatIce.ZONE = HeartwoodLayout.ZONE -- "sanctum": the zone whose Core pool the reward rolls from
GreatIce.AREA = HeartwoodLayout.PART -- "inner": the roll's area (rev 148's inner-only species), the presence

-- The clock (R47): seconds of OCCUPIED time (a player whose Heartwood is open stands in the Heartwood)
-- between two events: min(GAP_MAX, GAP_MIN + Exp(mean GAP_MEAN)), drawn from the server's own Random
-- when the clock starts and after every event. Never replicated before the announcement.
GreatIce.GAP_MIN = 10 * 60
GreatIce.GAP_MEAN = 50 * 60
GreatIce.GAP_MAX = 120 * 60
GreatIce.STEP = 1 -- seconds between clock steps (the 1 Hz pass; presence is read in the same pass)
GreatIce.STEP_MAX = 2 -- one step adds at most this many seconds (a stalled loop never jumps the clock)

GreatIce.LEAD = 45 -- seconds of announcement before the rise (toast, tree glow, GreatIceSoon)
GreatIce.PRESENCE = 600 -- seconds in this server's Heartwood (cumulative since joining) to be eligible
GreatIce.CAP = 2 -- full rewards per player per UTC day (profile `greatIce`)
GreatIce.DAY = 86400 -- a UTC day: os.time() // DAY

-- An untouched block waits FADE seconds. The first actual melt starts a fresh, fixed MAX_LIVE window.
GreatIce.FADE = 180
GreatIce.MAX_LIVE = 600

-- The block (R47): the Core class, a cube of SIZE studs standing in the court's centre. Its lines are
-- drawn for RARITY (the reward's floor; the block itself shows no pet and no rarity). LAYOUT_BIOME is the
-- block's Biome attribute, which sets its seam styles, bend and layout metric on the server and every
-- client (IceLogic.layout / thawFromAttributes). SCAR-06 call (docs/notes/RADIANT-SCAR-147.md "SCAR-06 as
-- built"): the spec's "sanctum" would make it a rite block (R34: a Scar Core block lights one line per
-- beam) and its layout metric holds fewer lines; "lobby" (Core Ice's) has the Scar's five styles and
-- holds up to 20 lines on a cube face (tools/sim/great_ice_probe.luau).
GreatIce.CLASS = "core"
GreatIce.RARITY = "legendary"
GreatIce.LAYOUT_BIOME = "lobby"
GreatIce.SIZE = 16
GreatIce.KIND = "great" -- Systems/Ice block kind (a shared event block, EventIceLogic.isEventKind)
GreatIce.SPAWN_KEY = "great#inner"

-- Strength (R47): w1 x n^0.9 player-seconds at the reference rate, 3 layers of clamp(n + 4, 8, 20)
-- lines. Dense overrides use the square event layout in IceLogic. Spec rev 156
-- (owner answer 3, 2026-12-09): every tracer melts at the reference pace (EventIceLogic.REFERENCE), so
-- this work is each participant's beam time, w1 x n^-0.1 s at the closing pace; w1 165 (was 180) keeps
-- the event at its designed 3-4 min for 1-4 players (tools/sim/great_ice_sim.mjs: medians 222, 208, 209
-- and 195 s; 180 left a solo player at the 240 s edge).
GreatIce.LINES_SPEC_MAX = 20
GreatIce.STRENGTH = { w1 = 165, exp = 0.9, plus = 4, lo = 8, hi = 20, layers = 3 }
GreatIce.PROGRESS_RATE = 4 -- GreatIceProgress changes at most this many times a second

-- The reward (R47): one sleepy pet from the Scar's Core pool with every tier below FLOOR removed, rolled
-- with the area AREA, always VARIANT, src SRC; Coins = max(INCOME_SECONDS of exhibit income, MIN_BASES x
-- the Scar's base income x the coin multiplier) x clamp(share x n, 0.5, 1.5); a melter who gets no full
-- reward gets PARTIAL of that.
GreatIce.FLOOR = "legendary"
GreatIce.INCOME_SECONDS = 300
GreatIce.MIN_BASES = 400
GreatIce.PARTIAL = 0.5
GreatIce.VARIANT = "radiant"
GreatIce.SRC = "great"
GreatIce.SOURCE = "GreatIce" -- Coins source (Analytics.SOURCES)
GreatIce.SKU = "reward"

-- Notify kinds: the announcement toast (only to players whose Heartwood is open) and the reward toast
GreatIce.NOTIFY_SOON = "greatIceSoon"
GreatIce.NOTIFY = "greatIce"
-- Spec rev 158: the WorldFx kind of the event's view { live, soon, phase, progress }, sent only to players
-- who can reach the Heartwood (Systems/GreatIce; was the Workspace attributes GreatIce*).
GreatIce.FX = "greatIceView"

-- The tree's reactions (contract with SCAR-05, docs/notes/RADIANT-SCAR-147.md §5): parts tagged TAG with
-- the attribute `Stage` 1 (root veins), 2 (crown buds) or 3 (crown blaze). The client brightens them by
-- stage; a ParticleEmitter under a stage 3 part plays at the crack (the petals). None: nothing happens.
GreatIce.TAG = "GreatTreeGlow"
GreatIce.STAGES = 3
GreatIce.RESTORE = 8 -- seconds after the end the tree and the block's dressing return to rest

return GreatIce
