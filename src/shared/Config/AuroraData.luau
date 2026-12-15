--!strict
-- Northern lights look (WTH-01). The owner's own design, 2026-12-04 (design/owner-input/
-- 2026-12-04-aurora-owner-design.md; it supersedes the earlier reference looks): "Все небо в цих лінях.
-- Вони дуже високо, але всі знаходять у одній горизонталі між собою. Вони можуть перетинатись. Кожна лінія
-- сяйва складається з багатьох секцій. Кожна сенкція - це високий квадратний стовп. І незалежно змінює свою
-- якравість періодично. Ближче до низу він сильно-зеленуватий, смарагдовий, прозорість ближче до 75%. Вверх
-- він стає стає синньо фіолетовим і прозорість прямує градієнтом до 0% між собою вони з'єднані у лінії у
-- вигляді шахматної доски. І мають постійно змінювати напрям." "НІЧОГО НЕ МАЄ БУТИ СИМЕТРИЧНО." "І полярне
-- сяйво має бути вижче хмар, які теж мають бути високо". Numbers only: the layout rules are in
-- Logic/AuroraLogic, the beams in the client's Effects/Aurora, the checks in tests/Aurora.spec.luau;
-- reasoning in docs/notes/AURORA.md.
--
-- One horizontal layer high above the clouds, as wide as the sky: lines of tall square pillars on a square
-- grid, each line a chain whose sections touch corner to corner (chessboard steps) or now and then side by
-- side, turning every one to three cells; lines cross. Each pillar is emerald and fairly opaque at the
-- bottom, turning blue-violet and fading out towards the top, and flickers on its own period and phase.
--
-- Rig space: studs from the aurora rig, which follows the camera with a short lag (parallax while the
-- player walks); +X east, -Z north, +Y up (altitude above the camera).

export type Key = { t: number, color: Color3 } -- a colour keypoint up a pillar (0 bottom, 1 top)
export type AlphaKey = { t: number, a: number } -- a transparency keypoint up a pillar

local AuroraData = {}

AuroraData.SEED = 21 -- picked 2026-12-04 night: every rule passes and no sky sector is empty (seeds 1-30)
AuroraData.ALTITUDE = 900 -- pillar bottoms above the camera (the clouds sit at 340-444, SkyData.LAYERS)
AuroraData.CELL = 80 -- grid cell = a pillar's square cross-section, studs
AuroraData.HEIGHT = { 340, 460 } -- pillar height range (every pillar its own), studs
AuroraData.RADIUS = 3800 -- the layer reaches this far from the rig: pillars down to about 13 degrees

-- Lines: a seeded walk on the grid. Each line starts at the emptiest of a few random points of the layer
-- and heads for the emptiest of a few random points near it, then for another, so lines fill the gaps and
-- run every way across the sky instead of radiating from the middle. Mostly diagonal steps (corner to
-- corner), sometimes a side-by-side step (a pair); the walk changes direction after a run of 1 to MAX_RUN
-- steps, never zigzags A-B-A-B, keeps two cells off other lines except to cross them, and never curls
-- back next to itself.
AuroraData.LINES = 16
AuroraData.LINE_CELLS = { 18, 40 } -- sections per line (every line a different length)
AuroraData.CANDIDATES = 10 -- random points tried for each start and heading (the emptiest wins)
AuroraData.PAIR_CHANCE = 0.2 -- a side-by-side step
AuroraData.MAX_RUN = 3
AuroraData.DRIFT = 0.55 -- heading drift per step, radians (max)
AuroraData.NEAR = 1.0 -- walk cost per cell of another line within two cells of a step
AuroraData.LOOP = 1.5 -- walk cost per cell of its own (older) within two cells of a step
AuroraData.LOW_LINES = 10 -- Low effects draws the LOW_LINES lines that cover the most sky
-- A line that runs within two cells of another for more than ALONGSIDE cells (parallel strands) is
-- grown again, at most REGROW times.
AuroraData.ALONGSIDE = 6
AuroraData.REGROW = 12

-- The far ring (owner 2026-12-04 night: "є далекі зони неба, де полярне сяйво чомусь не малюється"): the
-- main layer ends at RADIUS (pillars down to about 13 degrees), so the band over the horizon was empty.
-- More lines walk a coarser grid (SCALE x the cell, pillars HEIGHT_SCALE x as tall, so they read about as
-- large as nearer ones) in a ring out to OUTER. The ring's base sinks from ALTITUDE at INNER to LOW_ALT
-- at OUTER (gate 7: a 2-6 degree band over the mountain wall was still empty): seen from the rig that is
-- the same as the layer running on further out, bases down to about 4 degrees, still above the wall tops
-- (pillars rising from the horizon were rejected). Each draws one side face, the one facing the rig centre most.
AuroraData.FAR = {
	SEED = 52219,
	INNER = 3600,
	OUTER = 7200,
	SCALE = 2,
	HEIGHT_SCALE = 1.8,
	LINES = 14,
	LINE_CELLS = { 14, 30 },
	-- 450 until rev 108; the far clouds now reach 432 + 12 studs, and the ring's lowest base keeps 60 studs over
	-- the highest cloud top (rev 83: the aurora above the clouds): bases down to 4.05 degrees at OUTER (was 3.6)
	LOW_ALT = 510,
}

-- A pillar draws the two side faces that face the player (the rig centre) and, when near enough to be seen
-- from below (within about 45 degrees of overhead), its bottom face: a faint emerald square, with Low
-- effects too (without it the pillars overhead read as thin outlines).
AuroraData.BOTTOM_WITHIN = 1000 -- studs from the rig
AuroraData.BOTTOM_FACE_ALPHA = 0.72 -- transparency of the bottom face (fainter than the sides' base)

-- Colour and transparency up a pillar: emerald at the bottom, about 50 % opaque (owner 2026-12-04 night,
-- after seeing round 6b: "замість прозорості 75% знизу попробуй 50%"; was 75 %), through teal and blue to
-- violet, fading to nothing at the top (held a little longer low down, so the violet still shows).
AuroraData.COLORS = {
	{ t = 0, color = Color3.fromHex("#1FE08C") },
	{ t = 0.3, color = Color3.fromHex("#1FC0A8") },
	{ t = 0.55, color = Color3.fromHex("#3C78E0") },
	{ t = 0.8, color = Color3.fromHex("#6A4FE0") },
	{ t = 1, color = Color3.fromHex("#8A48E0") },
} :: { Key }
AuroraData.ALPHA = {
	{ t = 0, a = 0.5 },
	{ t = 0.5, a = 0.62 },
	{ t = 0.8, a = 0.82 },
	{ t = 1, a = 1 },
} :: { AlphaKey }

-- Brightness: each pillar flickers between FLICKER[1] and FLICKER[2] of EXPOSURE on its own period and
-- phase (no wave in lockstep). The floor keeps a dim section visible: at 0.3 a section in its dim phase
-- vanished and the line read as having gaps (owner 2026-12-04 night: "є пропуски секцій").
AuroraData.EXPOSURE = 1.1
AuroraData.FLICKER = { 0.55, 1 }
AuroraData.PERIOD = { 2.2, 7.5 } -- seconds
AuroraData.SLICES = 2 -- the client updates 1/SLICES of the pillars per 10 Hz tick

AuroraData.FOLLOW_LAG = 8
AuroraData.FOLLOW_SNAP = 400 -- a jump this far (teleport, zone move) re-centres the rig at once

-- Budgets (phone first). Caps for the offline checks; the cost on the A06 is still to be measured in Studio.
AuroraData.MAX_BEAMS = 1400 -- with the far ring (1300 drawn); the A06 cost is still to be measured
AuroraData.MAX_BEAMS_LOW = 850

return AuroraData
