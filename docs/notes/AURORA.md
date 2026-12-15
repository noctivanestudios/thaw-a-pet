# Aurora Night sky: aurora and blocky clouds (WTH-01 visual debt, 2026-12-04)

Status: round 6 follows the owner's own design (spec revision 83). It is built, passes the offline checks
and has an offline Blender preview. It has NOT been seen in Studio yet. Rounds 4 and 5 are superseded.

## Owner requests, verbatim, in order (later ones win)

1. "Північне сяйво вже краще ніж було. Але може його чуть більш мульташним?" (Make the aurora a little
   more cartoony.)
2. "Стій, це полярне сяйво це ж івент", with the reference image
   `C:/Noctivane/Sandbox/thaw-a-pet/aurora-reference/owner-reference.png`. The aurora is the event's hero.
3. "А от квадратні хмари і сонце - це та, я це хочу бачити" (square clouds and sun). The square sun and
   moon are still open.
4. "Щось північне сяйво не відповідає референсу" (the aurora does not match the reference).
5. "та це с'яйво не має виглядати як просто 2д лінії в небі. Вони мають виглядати як 3д об'єкти" (it must
   not look like flat 2D lines in the sky; it must look like 3D objects).
6. "І воно має простягатись на усе небо" (it must stretch across the whole sky).
7. "Хмари мають менші, вище і мати різні форми. Не просто з одного квадратів. Північне сяйво яке ти зробив
   - це тупо якісь стовпи світла в небо? Це по твоєму нормально?" (clouds smaller, higher, different
   shapes, not single squares; the aurora was pillars of light into the sky.)
8. "ХМАРИ І ПІВНІЧНЕ СЯЙВО ТОЧ В ТОЧ ЯК В Complementary Shaders - Reimagined майнкрафту мають бути" (clouds
   and aurora exactly as in the Minecraft shader pack Complementary Shaders - Reimagined).
9. On round 4: "Це по твоєму схоже на те що у Complementary Shaders - Reimagined? Я скажу тобі - НІ" (Do
   you think this looks like Complementary Reimagined? I'll tell you: NO.)
10. The owner's own design (`design/owner-input/2026-12-04-aurora-owner-design.md`): "Дивись, як я уявляю
    полярне сяйво. Все небо в цих лінях. Вони дуже високо, але всі знаходять у одній горизонталі між
    собою. Вони можуть перетинатись. Кожна лінія сяйва складається з багатьох секцій. Кожна сенкція - це
    високий квадратний стовп. І незалежно змінює свою якравість періодично. Ближче до низу він
    сильно-зеленуватий, смарагдовий, прозорість ближче до 75%. Вверх він стає стає синньо фіолетовим і
    прозорість прямує градієнтом до 0% між собою вони з'єднані у лінії у вигляді шахматної доски. І мають
    постійно змінювати напрям. … НІЧОГО НЕ МАЄ БУТИ СИМЕТРИЧНО. У смар теж прибери симетрію. ЦЕ ЗАПИШИ У
    ДОКУМЕНТАЦІЮ І Реалізуй"
11. "І полярне сяйво має бути вижче хмар, які теж мають бути високо" (the aurora must be above the clouds,
    which must also be high).
12. On round 6b (2026-12-04 night): "ООО, полярне с'яйво те що я хотів, нарешті. Але. Бачу є пропуски
    секцій. І замість прозорості 75% знизу попробуй 50%" (this is the aurora I wanted; but there are gaps in
    the sections; try 50 % at the bottom instead of 75 %).
13. "і зараз є далекі зони неба, де полярне с'яйво чомусь не малюється. Треба поправити" (far areas of the
    sky have no aurora; fix it), with a screenshot of the empty band over the horizon.
14. Clouds: "хмари мають бути з 1 шару, не з 2-3. І рухатись повільно. і мати прозорість 75%", "І може чуть
    чуть нижче їх", then "При clear skies бачу по краям достатньо хмар, а прям над хабом щось їх дуже мало.
    Чуть збільш кількість хмар" (`design/owner-input/2026-12-04-clouds-one-layer.md`).

Request 10 replaces the reference shader pack as the target for shape and colour, and its emerald base wins
over the earlier "not emerald". The owner's points, as checked:

1. The whole sky is full of lines, very high, all in one horizontal layer above the high clouds; lines
   may cross.
2. A line is a chain of many sections; each section is a tall upright square pillar.
3. Each section's brightness changes periodically and independently.
4. Strong emerald at about 50 % opacity at the base (request 12; was 75 %), blue-violet towards the top,
   the opacity fading to 0.
5. From above, the sections sit on a chessboard: corner to corner, sometimes side by side; a line keeps
   changing direction; lines cross (an X in the sketch).
6. Nothing symmetric or repeated, in the lines and in the clouds (every cloud irregular, no two alike).
7. Aurora Night only; it covers the whole sky in every direction and reads as 3D.

## References (private, never copied into the game)

- Owner reference: `C:/Noctivane/Sandbox/thaw-a-pet/aurora-reference/owner-reference.png`.
- Shader-pack research pack (superseded as a target by request 10, kept for the cloud night tone):
  `C:/Noctivane/Sandbox/thaw-a-pet/aurora-reference/complementary/`.
- Licence of the pack: Complementary License 1.8, all rights reserved. We copy no code, textures or
  screenshots, and the name never appears in the game.

## Round history

| Round | Aurora | Verdict |
|---|---|---|
| 1–3 | horizontal textured bands | "better", then "not like the reference", then "2D lines" |
| 3D v1 | tall vertical panels standing on the horizon, folded | owner: "pillars of light" |
| 4 | 4 high horizontal ribbons, wide folded panels | owner: "NO"; gate failed (`aurora-studio/r4_*.jpg`) |
| 5 | 4 high curtains of soft overlapping strips | built offline; superseded by the owner's design |
| 6 | the owner's design: lines of square pillars on one high grid layer | offline preview `aurora-studio/owner_v1/` |
| 6b | round 6 in Studio, regrow + seed 21 | owner: "те що я хотів" (approved); gaps, 50 %, far sky empty |
| 7 | 50 % base, flicker floor 0.55, far ring of lines 3600–7200 studs | Studio gate `aurora-studio/gate-7/` |

## Round 6 design (spec revision 83)

Version 6a (`owner_v1`): 10 lines on a 2500-stud disc at 640 studs, 60-stud cells, cell-grown cloud
outlines. The offline review found it not ready:
- Sparse, patchy sky: empty sectors in every view and an empty zenith.
- Lines radiating from the middle (a pinwheel).
- Crossings that became blobs, and regular A-B-A-B sawtooth runs.
- Opaque bottom caps and weak flicker.
- Clouds that read as Tetris pieces.

Version 6b (`owner_v2`) is the current build:

- **Aurora** (`Config/AuroraData`, `Logic/AuroraLogic`, `Effects/Aurora`, shared seed stream `Logic/Stream`):
  - One layer: every pillar base 900 studs above the camera. The clouds sit at 440–470, so the aurora is
    always well above them. The rig follows the camera with a lag (parallax) and snaps after a teleport.
  - Grid cell 80 studs; pillars 340–460 studs tall (more than four cells), square in cross-section.
  - The layer reaches 3800 studs, so pillars come down to about 13°. The band below stays clear on
    purpose: the owner wants the lines very high, and pillars rising from the horizon were rejected.
  - 16 lines, 18–40 cells each, every length different. A line is a seeded walk:
    - Mostly corner-to-corner steps, with side-by-side pairs.
    - A turn every 1–3 cells: no straight run longer than 3, and no A-B-A-B zigzag.
    - Starts are random points of the layer, uniform by area and kept apart.
    - Each line heads for a point in a random direction, wandering on the way, and picks a new point
      when it arrives.
    - A line keeps off other lines except to cross them, and never curls back next to itself.
    - A cell shared by two lines draws once.
    - A line that runs within two cells of another for more than 6 cells (parallel strands) is grown
      again (`ALONGSIDE`, at most `REGROW` 12 tries, seeded). Seed 21 (of 1-30): every rule passes and
      every sky sector (8 octants x 3 distance rings) holds at least 5 pillars.
  - Drawn with texture-free Beams on the two side faces that face the player. Pillars within 1000 studs
    also draw a faint bottom face (transparency 0.6).
    - Colour: #1FE08C emerald at the base, then #1FC0A8, #3C78E0 and #6A4FE0, to #8A48E0 violet at the top.
    - Transparency: 0.25 at the base, 0.42 at half height, 0.72 at 80 %, 1 at the top.
    - LightEmission 1, LightInfluence 0.
  - Flicker: each pillar has its own period (2.2–7.5 s) and phase, with brightness from 0.3 to 1 on an
    eased sine. One 10 Hz loop updates half the pillars per tick (all of them while the weather fades)
    and allocates nothing per frame.
  - Low effects: the 10 lines that fill the most of the sky (picked greedily per octant and distance
    ring), with no bottom faces.
  - Budget: 991 beams Full (cap 1100), 620 Low (cap 700). The cost on the A06 is not measured yet.
- **Clouds** (`Config/SkyData`, `Logic/SkyLogic`, `Effects/SkyClouds`):
  - One layer 440 studs above the camera, in uneven clumps with clear sky between them, out to 2400 studs.
  - Each cloud is 3–5 overlapping boxes, 30–90 studs a side, edges on a 10-stud grid.
    - Every box is on its own height step (3 studs per step, in a shuffled order), so the outline is an
      irregular stepped blob.
    - Outlines with any mirror or turn symmetry are regrown.
    - No two clouds share an outline, including after turns and mirrors.
  - Each box is a lit top over a darker, bluer, inset underside.
  - 35 clouds, 210 parts (budget 380). Aurora Night shows 65 % of them.
  - Night #8C92B4 (dim slate on screen), day #E7DCD8.
- **Checks**:
  - `tests/Aurora.spec.luau` has one test per owner point, plus the budget. It also rejects a hub in the
    middle and A-B-A-B zigzags.
  - `tests/Sky.spec.luau` checks the clouds: layer, clumps, no touching, no symmetry, no repeats, one
    step per box, box and width variety, flat two-tone slabs, weather shares and budget.
  - `tools/sim/aurora_stats.luau` prints lines, beams and coverage per octant and distance ring.
- **Offline preview**: `lune run tools/sim/aurora_stats.luau --json build/aurora_layout.json`, then
  `blender -b --factory-startup -t 4 --python tools/aurora_preview.py -- build/aurora_layout.json <dir>
  <prefix> [low]`. It renders 7 player-eye views and a top-down map. Output:
  `C:/Noctivane/Sandbox/thaw-a-pet/aurora-studio/owner_v1/`, `owner_v2/` and `owner_v2_low/`.

## Open

- The Studio gate: low angle, horizon, up, N/E/S/W, day, and the A06 phone shot, with a visual review of
  points 1–7. Also measure the beam cost on the A06.
- Sky colour: the round-4 gate saw a black sky where the night should be navy. This needs the
  Atmosphere and Sky tint at Aurora Night (WeatherData).
- Day clouds were invisible in round 4; check by day.
- The square sun and moon (SkyBodies, Neon squares 3000 studs out) are built but invisible in Clear: the
  frosty haze (Atmosphere Density 0.46) hides anything that far (gate 6b, `aurora-studio/gate-6b/`).
  Round 7 probes the fix (closer squares or a square engine-sun texture).
- Gate 6b also saw: T/L outlines on some clouds, opaque dark cloud slabs in front of the aurora at night,
  a black (not navy) aurora-night sky, violet barely showing at the top.

## Round 7 (2026-12-04 night, owner away; decided without asking, reversible)

- **Gaps in sections** (request 12): a dim flicker phase read as a missing section, so the flicker floor
  went 0.33 → 0.55 (`AuroraData.FLICKER`).
- **50 % at the bottom** (request 12): `ALPHA` ramp 0.5 / 0.62 / 0.82 / 1 (was 0.25 at the base), bottom
  face 0.72. Aurora.spec test 4 checks 0.5 ± 0.05.
- **Far sky** (request 13): the main layer ends at RADIUS 3800, pillars down to about 13° over the
  horizon, so the band below was empty. A far ring (`AuroraData.FAR`): 14 more lines walk the same
  chessboard walk on a 2× grid between 3600 and 7200 studs, pillars 1.8× as tall, bases down to about 7°
  (still clear of the horizon). Each far pillar draws one side face (the one facing the rig centre most),
  no bottom face. Low effects draws every other far line. `AuroraLogic.lines()` is unchanged (same seed,
  same lines); `farLines()` is new. Beams: 1300 Full / 775 Low (caps 1400 / 850). The A06 cost has not
  been measured yet.
- **Clouds** (request 14): see `design/owner-input/2026-12-04-clouds-one-layer.md`.
  - One flat slab per cloud, drawn as non-overlapping rectangles: one height, THICK 8, no underside part.
  - Transparency 0.25, 370 studs up (was 440).
  - The clouds hang in the world and drift with one wind at 3 studs/s on server time. They wrap round a
    square of 2 × 2500 studs centred on the camera.
  - 40 clumps spread over the whole square, with gaps measured across the wrap seams: 60 clouds,
    217 parts. Clear weather shows 0.6 by day (was 0.5) and 0.4 at night (was 0.35).

### Gate 7 and the fixes (b108a29)

Gate 7 (`aurora-studio/gate-7/VERDICT.md`) found:
- The cloud drift was broken: a float32 Vector3 wind offset at server time ~1.8e9 moved in 512-stud steps.
- The clouds in Clear were grey ghosts, darker than the hazy sky, and invisible past ~700 studs.
- There were fewer clouds over the hub than at the edges.
- Outlines were T/L/S chains.
- A 2–6° band over the mountain wall was still empty of aurora.
- The aurora itself passed: 50 % base, no gaps in the lines, the far ring reads as the same aurora.
- A probe of the sun showed that engine sky bodies are not fogged by the haze, while Neon parts are
  readable only within ~800 studs, which puts them in front of the clouds and blocks the sun rays.

Fixes:
- Drift in plain numbers.
- The engine sun and moon with the built-in square texture `rbxasset://textures/SelfView/whiteRect.png`
  (5.5° / 4.2°). This replaces the Neon part bodies; there is no moon-spot texture, since that would need
  an upload.
- Self-lit (Neon) clouds, day #EEF1F6 and night #3B4058, colours to be tuned in gate 8.
- The cloud field wraps at ±900 studs: 45 clouds, 186 parts.
- Blob outlines: each box is laid over a cell of the outline so far.
- The far aurora ring sinks from 900 to 450 studs outward, so its bases reach ~4°.

### Gate 8 (`aurora-studio/gate-8/VERDICT.md`) and the tune

Passed:
- Drift: 3.000 studs/s, smooth.
- Square sun (5.5°) and moon (4.15°) visible in Clear.
- Aurora: the gap over the wall went from 2.3–6° to 0–2°, no pillar rises from the horizon, and the far
  ring reads as the same aurora.
- Low effects.

Tuned from its colour sweep (cloud luma minus sky):
- Day #FFF4E0: +114 near, +79 mid.
- Clear night #7A84A3: +52 near; it was +1, so the clouds were invisible.
- Aurora night keeps #3B4058 through `WeatherData.nightCloudTint`, because the Clear colour glows white
  with bloom there.

The sun and moon now hide from Atmosphere density 0.6 (blizzard); the engine had drawn them at full
brightness in a blizzard.

Left:
- The engine turns the squares 30–45° when seen straight up.
- The clouds read as flat plates (2–6 rectangles each), like the reference shader pack's clouds.
- Snowfall clouds are weak (+26) and blizzard clouds invisible (+3), which is natural in a white-out.

## Round 8: cloud sections (2026-12-04 night, owner back)

Owner requests, in order (verbatim in `design/owner-input/2026-12-04-clouds-one-layer.md`):
- one layer, with no top and no underside;
- equal square sections, 3–15 per cloud, never overlapping, not symmetric;
- rounded corners where a section sticks out;
- a sun and moon that are square, flat and rounded.

Built (e3d1173, 0878ab2):
- **Shape.** `SkyLogic.shape` grows a cloud section by section. A spot is weighted by (neighbours)², so
  clouds come out compact, and every cloud fits within 6×6 sections. A shape is rejected when it is
  symmetric or when another cloud already uses it.
- **Pieces.** `SkyLogic.pieces` splits each section 3×3. Each outer corner's ninth becomes a quarter-disc
  of radius 12 studs. The rest is covered by greedy non-overlapping rectangles.
- **Rendering.** `SkyClouds` gives each cloud one invisible carrier part with a SurfaceGui on its
  bottom face: PixelsPerStud 2, LightInfluence 0, Brightness 1.3, MaxDistance 0. The straight pieces
  are frames; each corner is a clip frame holding a circle with UICorner 0.5.
- **Fade.** A cloud fades out between 0.72 and 0.95 of WRAP, in 8 steps, so the wrap never pops.
- **Sun and moon.** The texture is `ui/btn_white.png`, a 20 px rounded square in a 24 px sprite. The
  sizes are scaled so the sun stays 5.5° across and the moon 4.2°.
- **Numbers.** 34 clouds, 741 frames (MAX_PIECES 900); section counts span 3–15.

Open for the Studio gate:
- whether the Atmosphere haze fogs a SurfaceGui the way it fogs parts. If it does not, retune the
  fade or the colours;
- the brightness of the sheets by day and night against the old Neon numbers;
- the rounded sun and moon in Clear by day and night.

## Rev 108: cloud layers, sizes and underside (2026-12-05)

The clouds hang in two layers at their own heights and speeds: near at 340–364 studs and 3.6 studs/s, far
at 386–432 and 2.7 studs/s. They come in three size classes and have a grey-blue underside.

The far ring's lowest base moved from 450 to 510 studs (`AuroraData.FAR.LOW_ALT`). It stays 60 studs over
the highest cloud top (444), and its bases now reach 4.05° at the far edge.

Details and the Studio checklist: `docs/notes/CLOUDS-2026-12-05.md`.

## 2026-12-10: keep clear of tall landmarks

Owner, on the clouds crossing the Heartwood's tree: "Щоб і полярне с'яйво такого не робило". Some pillars
could stand inside a landmark in `SkyData.KEEP_CLEAR`. Others could show in front of it, when the sight line
from the camera through the pillar runs on into the envelope. Both kinds fade out (`AuroraLogic.keepClear`,
times the brightness in `Effects/Aurora`). Today nothing is dimmed from any reachable spot: the bases hang
510-900 studs over the camera and the tree is 640 tall. The guard is there for a taller landmark or a lower
aurora. `tests/SkyKeepClear.spec` tests 5 and 6.
