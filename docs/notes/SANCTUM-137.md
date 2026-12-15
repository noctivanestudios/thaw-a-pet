# Spec rev 137: the Sanctuary, a woodland in a holy bloom

Owner, 2026-12-08 (`design/owner-input/2026-12-08-sounds-loadouts-forge-rail.md`): "Sanctum біом трохи
переробити. Давай ніби це мав бути біом похожий на першу зону(звичайно з іншими декораціями), але він
заражений божественістю. Ніби hollow і corruption в Terraria. і показати, ніби де не де там ще є шматки
нормального біому". Decided while the owner was away, revisit. Branch `feat/sanctum-137` from
`integration-9` (8d62e76). Decisions: `design/DECISIONS.md` "spec revision 137". The GAME_SPEC header and
`features.json` stay at 139 (136, 138 and 139 are parallel revisions). No plan feature, no gameplay rule
or number changes.

## What was built

- **Base woodland** (`world/Hallow.luau` PROPS, `Scenery.STYLE.sanctum`): the zone's own species, so it
  reads like zone 1's snowy woodland without its birches.
  - Willow: a wide crown in three tiers, two drooping lumps and hanging strands.
  - Rowan: a tall trunk, a fork, three leaf clumps and red berries.
  - Also juniper, a mossy boulder, and the shared stump and log.
  - Snowdrop (round 3): three stems with leaf blades, white and green petals, a dull yellow eye.
  - These replace the old gold trees, pillars and urns.
- **Bloom field** (`Hallow.newField`, `Hallow.level`, `Hallow.stage`):
  - `level = 1.2 - d/250 + 0.55 * (noise + 0.5 * noise2)`, measured from the heart (the terraces).
  - Stages: wild < 0.36 < turning < 0.58 < hallowed.
  - It is deterministic and uses its own `Random` stream (seed + 9). Only the Sanctuary changes; the other
    areas' `Kit.signature` matches the base build exactly (offline check, `build/sig137.luau`).
- **Hallowed props** (`Hallow.dress`):
  - Gilded bark and three root flares instead of a square foot.
  - Crystal leaves in two tones, pearl and gold.
  - Marble stone, with a gold stone set into a boulder's top.
  - A gold circlet round the crown's top tier.
  - Thin crystal drips for willow strands.
  - Gold, white and rose prisms.
  - The bloom's own props stand where ice and snow props would: crystal clusters (a marble mound,
    leaning prisms, a glowing core), crystal sprouts and light lilies (three stems, crossed pearl, cream
    and rose petals, one glowing bud).
  - Nothing transformed carries frost or an ice shell. Willows are never encased.
- **Turning props** on the front are gold on the side facing the heart: a gold skin over half the crown
  or stone (`Covers`), a gold vein up the trunk and prisms at the foot.
- **Surviving pockets** (`Hallow.pickPockets`, `Hallow.pocketWoods`):
  - 2 or 3 pockets, one per depth band, radius 22-31, with ragged 12-stud noise borders.
  - They keep clear of the landmark and of each other, and need at least half the disc open.
  - Each holds wild trees and undergrowth, green moss patches (Grass), a turned tree on its border and
    crystal sprouts creeping in.
- **Ground** (`Hallow.ground`):
  - Thaw patches take the stage colour: smooth gold, pale turning tone or moss. A hallowed patch within
    4 studs of the path's edge keeps the pale tone.
  - Up to 6 smooth gold discs, kept the same gap off the path.
  - Forking gold veins round the heart, painted flush on the snow at 0.03 as mitred polylines. The first
    two segments of each vein are Neon. They do not collide and are not hit by rays.
- **Light and effects**:
  - At most 6 mote emitters, 45 apart and none within 62 studs of the heart (the sun has its own).
  - At most 3 warm PointLights.
  - The zone's cold grade (rev 11) is unchanged.
  - In the Sanctuary, Wood folds to SmoothPlastic and Rock to Sandstone, which keeps the zone at
    8 materials.
- **Landmark** (`world/Landmarks.luau`, `BUILDERS.sanctum`):
  - The terraces and the rising sun are kept.
  - Two crystal growths stand on the terraces.
  - The crystal clusters stand behind the line from the entry to the stairs.
  - Willows (two arcs) leave the Hidden Shrine's spot clear.
  - Rowans stand behind the landmark, and three light lilies by the foot of the stairs.
  - Since round 3, every one of these keeps its footprint a stud outside the bottom terrace and the
    stairs (`keep` predicate on `ringOf`/`groveOf`).
- **Unchanged**: paths, ice block fields, secrets (Secrets.spec green, no "no room" warning), the Ember
  pit and the gates. Veins, gold ground and pockets keep off the pit and the gates.

## Counts

**Offline** (`lune run tools/sim/sanctum_probe.luau`, `--old <dir>` for an older build):

| Build | Parts | Emitters | Lights | Neon | Materials | Decor (world_probe) |
|---|---|---|---|---|---|---|
| Before (integration-9) | 2812 | 0 | 0 | 22 | 8 | 209 |
| Round 2 (fed3aac) | 3394 | 7 | 1 | 64 | 8 | 230 |
| Round 3 (this head) | 3111 | 7 | 3 | 58 | 8 | 204 |

- The materials are the same 8 in every build: Brick, Cobblestone, Glacier, Grass, Neon, Sandstone,
  SmoothPlastic, Snow.
- Round 3, by stage: wild 35, turning 35, hallowed 113.
- Round 3 pockets:
  - (2, -3531), r 30: wild 9.
  - (-89, -3707), r 23: wild 7.
  - (78, -3765), r 31: wild 6, turning 1.
- 76 vein segments, 64 gold thaw patches.

Round 3 diagnostics, round 2 → round 3:

| Check | Round 2 | Round 3 |
|---|---|---|
| Landmark props reaching into the terraces or stairs | 2 | 0 |
| Lilies overlapping another prop's ground parts | 3 of 17 | 0 of 14 (lilies and snowdrops) |
| Gold patches within the path gap | 1 | 0 |
| Shared leaf-plate `Flowers` in the zone | several | 0 |

**Studio** (Edit, the round 2 code, build version 19; the last build seen in Studio):
- Parts 3080, emitters 7, lights 3, neon 52, 8 materials, decor 206, 75 vein segments.
- Stages: wild 41, turning 28, hallowed 119.
- Two pockets: (-16, -3568) r 26 and (60, -3835) r 24.
- Studio's `Random` differs from Lune's, so the landmark's open side and the scatter differ from the
  offline build. Both pass lint.
- PlacementLint: 0 fails. SpatialAudit: floating 13 (backdrop and Base pieces only), sunk 0. The rows it
  flagged (junipers, boulders, thaw candidates) are PlacementLint-clean.
- Specs in Studio: 67 passed, 2 failed. Both failures predate this branch: ALB-01 pit spots, and SEC-02
  18/19 (hub Snow Friend).

**The round 3 fixes have not been built in Studio** (Studio passed to another agent).

## Checks (this head, offline)

- `node tools/rbx-check.mjs`: format ok, lint/types 0 errors 0 warnings, rojo build ok, PASS.
- Compile check (integration-9's `build/compile-check.luau`, not in this branch's base):
  - `world tests`: 158 files, 0 errors.
  - With `src`: 1 error, `CollectionController.luau` out of local registers. It predates this branch
    and was fixed on integration-9 in b9338ef, after this branch's base.
- `lune run tools/sim/world_probe.luau`: total fails none. Sanctum: decor 204, 12 lamps.
- `lune run tools/sim/run_specs.luau --dom World.spec PlacementLint.spec Secrets.spec Materials.spec EmberMark.spec IceSpawn.spec`:
  77 passed, 0 failed, 3 skipped (Play-only or live-world tests).
- Per-area `Kit.signature` of the offline build against the base (8d62e76): only `Biome_sanctum`
  differs.
- New World.spec assertions (rev 137 test):
  - pocket and stage attributes;
  - skins face the heart;
  - no landmark prop reaches into Terraces/Stairs;
  - no gold patch within `Hallow.GOLD_PATH_GAP` of the path;
  - no `Flowers` in the zone, and at least one snowdrop.

## Visual review

Images: `C:/Noctivane/Sandbox/thaw-a-pet/sanctum-137/`. There are 4 sets:
- `before/`: 6 fixed cameras.
- `after-iter1/`: 10 views.
- `after-iter2/`: 13 views, with tree, halo and rowan close-ups.
- `after-iter3/`: 14 views, with lily and terrace close-ups.

Each set was reviewed by a short-lived opus visual-review agent.

**Round 1 (after-iter1).** Overall better than before: the gradient from the landmark reads, and pocket 1
is clearly visible.

| Defect | Severity |
|---|---|
| Hallowed crowns were stacked lilac, white and gold slabs with bars sticking out (the square halo) | medium |
| Gold ground discs read as sand stains | medium |
| Veins read as ropes | medium |
| Lilies read as stools | medium |
| Strands read as table legs | medium |

Fixed in 99ee2f7.

**Round 2 (after-iter2).** Clearly better than round 1 everywhere, and the pockets work. Not ready for the
owner.

| Defect | Severity |
|---|---|
| Hallowed trees read as tables, pavilions or signposts (square foot, flat slab) | high |
| Lilies on a leaf plate read as stools | medium |
| Gold patches overlap and sit by the path | medium |
| Crystals read lilac | medium |
| A crystal cluster blocks the stairs | medium |
| The circlet | low |

Fixed in fed3aac.

**Round 3 (after-iter3).** **Not ready for owner review.** Lilies, crystals and pockets now work:
- the rose reads warm;
- the lily close-up "reads as little flowers";
- pocket 1 is "the strongest wild read".

Open defects at that point:

| # | Defect | Severity | Status at this head |
|---|---|---|---|
| 1 | Hallowed willows and rowans still read as signposts or tables (Y trunk with slabs sideways; rowans look like willows, berries hidden) | high | open |
| 2 | Gold patches next to the path (east_mid, overview, exit_area), seam lines, a near-row along the path (border_2) | high/medium | fixed offline (path gap) |
| 3 | Lilies, crystalBloom2 and rowan1 clip into the bottom terrace; a lily cut by an ice slab | medium | fixed offline |
| 4 | Lilies inside boulders | medium | fixed offline |
| 5 | The old flower on a green leaf plate still in many clusters (as `lightLily2`) | medium | fixed offline (snowdrop) |
| 6 | The circlet reads as a lid | low | open |
| 7 | Unclear pale blocks near the path (exit_area, pocket_2) | medium/low | open |

Best images for the owner (round 3, round 2 code):
- `C:/Noctivane/Sandbox/thaw-a-pet/sanctum-137/after-iter3/landmark.png`
- `C:/Noctivane/Sandbox/thaw-a-pet/sanctum-137/after-iter3/pocket_1.png`
- `C:/Noctivane/Sandbox/thaw-a-pet/sanctum-137/after-iter3/overview.png`

## Open items

- **Hallowed tree silhouette (high).** This needs a Studio round with screenshots. Ideas:
  - 3-5 offset, rounded crown lumps at different heights instead of a flat tier stack;
  - a tapered trunk;
  - rowan berries visible on the turned tree;
  - different silhouettes for rowans and willows.
- **Circlet (low)** and **unclear pale blocks (medium/low)**: judge them again in Studio after the
  silhouette work.
- **Round 3 fixes unseen in Studio.** The terrace clearance, companion gaps, slab keep-off, gold path gap
  and snowdrops are verified only by offline specs and the probe. The next Studio round needs screenshots
  of the landmark foot, east_mid, exit_area, border_2, pocket_1 and a snowdrop close-up.
- **Studio state:** resolved in round 2 (below). The patched WorldBuilders and `NV_Main137` are gone.
- Round 2 (spec rev 143) answers the tree silhouette, circlet and pale-block items; see its open items.
- Phone and low-end checks are deferred (owner, 2026-12-08: desktop first).

## Round 2 (spec rev 143)

### Request and branch

Owner (`design/owner-input/2026-12-08-sanctum-round2.md`):
- "замало елементів і декорацій нормальної зони" (too few elements and decorations of the normal zone);
- "мені монумент ок, але піраміди ще одної не треба. Треба ще якось зробити цю зону більш виразною та
  особливою" (the monument is fine, but no second pyramid; make the zone more expressive and special);
- "Також прибери хмари з sanctum" (also remove the clouds from Sanctum).

Branch `feat/sanctum-137-r2`: `feat/sanctum-137` plus `integration-10`. Decisions: `design/DECISIONS.md`
"spec revision 143". The GAME_SPEC header and `features.json` are now at 143. `World.BUILD_VERSION` is 22.

### What changed

**Landmark** (`world/Landmarks.luau`, `BUILDERS.sanctum`, `Landmarks.SANCTUM`):
- The terraces and stairs are replaced by `Hill`, about 20 leaning rock masses round a level plateau
  (top 13):
  - the far side has a spur, the path side a crag that rises above the plateau;
  - the back splits into two tall halves (`BackL`, `BackR`, up to 24) leaning apart round the cleft;
  - 13 rough `Steps` climb at a slant (STEP_X0 9 to STEP_X1 -1). Every rock keeps STEP_CLEAR 5.6 from
    the flight's line, measured to its tilted box;
  - gold `Cracks` run across the plateau.
- `Source` holds the giant crystals and the heaved slabs:
  - the cleft floor and its glow strip;
  - six giant cleft crystals; `Crystal1` has a Neon `Core` and a light;
  - three flank crystals, each with a heaved rock slab.
- `SunGate` is unchanged and now stands on the plateau.
- `LightColumn`: a Neon cylinder of 340 studs plus a `Glow` Beam. Not solid, not queried.
- `Floaters`: five crystal shards, each with tips, a side prism and a Neon core.
  - The model is `Floating` and `AuditIgnore`.
  - Its parts are not solid, are tagged `HallowFloat` and carry FloatAmp, FloatPeriod and FloatPhase.
- The heart tree (`Hallow.heartTree`, scaled by `HEART_SCALE` 1.8).
- A transformed grove on the far side and the path-side crystal clusters and lilies. A `keep` predicate
  keeps them clear of the hill, the flight, the heart tree and each other.

**Bloom** (`world/Hallow.luau`):
- Pockets: up to four of them, radius 27-37, with dense woodland, a frozen pond (`f.ponds`; trees and moss
  keep off its rim) and a frontier.
- Trees: willow, rowan and fir with lump crowns. Transformed crowns are saturated opaque gold. A crest of
  small points comes out of 3-4 lumps.
- Six painted veins, with no Neon.
- A turned or transformed stone loses its moss and gets no skin.

**Other world files:**
- `world/Scenery.luau`: the backdrop "crags" (no cumulus props). The frost cap lies inset and thin on the
  crown lumps of Bloom-staged props. `fir` is registered.
- `world/ConnectLint.luau`: skips a model marked `Floating`.
- `world/Secrets.luau`: the shrine moves to `L(0, -40)`; Lantern 4 moves beside the lowest step.

**Sky** (commit `1d8a27c`): `SkyData.CLEAR_ZONES`, `SkyLogic.clear` and SkyClouds' fade. Clouds fade
out before their edge reaches the Sanctuary.

**Client:** `src/client/Controllers/HallowFloatController.luau`. It runs one looping sine tween per
tagged part and cancels it when the tag is removed (streaming).

### Counts

| Build | Parts | Emitters | Lights | Neon | Beams |
|---|---|---|---|---|---|
| Round 1 (Lune, `--old`) | 3111 | 7 | 3 | 58 | 0 |
| Round 2 (Lune) | 4822 | 9 | 5 | 55 | 0 |
| Round 2 (Studio Edit) | 4724 | 9 | 4 | 59 | 1 |

- Offline stages: wild 123, turning 49, hallowed 107.
- Offline pockets: wild 26 / 20 / 21 / 36. There are 4 frozen ponds and 102 vein segments.
- Studio landmark props: HeartTree 1, WillowHallowed 2, RowanHallowed 1, FirHallowed 1, BoulderHallowed 1,
  CrystalBloom 3, LightLily 1.
- `world_probe`: total fails none.

### Checks

- `node tools/rbx-check.mjs`: PASS. Format ok, lint and types 0/0, compile 429 files with 0 errors, Rojo
  build ok. `wally install` was needed for ServerPackages.
- `lune run tools/sim/run_specs.luau --dom World.spec Secrets.spec SecretsEngine.spec PlacementLint.spec EmberMark.spec IceSpawn.spec WorldLimits.spec Sky.spec`:
  98 passed, 0 failed, 6 skipped (Play-only and live-world tests).
- `Lighting.spec` cannot run offline (Lighting is not emulated). It is unchanged on this branch.
- New and changed tests:
  - World.spec "rev 143": no terraces; a rock hill with a level plateau at 13; the steps meet it; the
    gate on top; 5 or more cleft crystals; the column is tall, not solid and has a Beam; the floaters are
    `Floating`, not solid, tagged and above 35; one transformed heart tree; Fir, Stump, Log, Boulder and
    FrozenPond present; every pocket holds 10 or more wild props; no `Puff` backdrop parts.
  - The rev 137 test now measures pocket area under a third of the zone (was a prop count).
  - Its pocket, emitter, light, Neon and glow bounds changed, and its clearance folders are now
    Hill/Steps/Source.
  - Sky.spec "rev 143": the zone, its corners and edges are clear; the lobby and zone 1 are full; the fade
    is gradual over the margin.
- Studio Edit (strict build):
  - PlacementLint 0 fails, 0 warnings; ConnectLint 0 islands.
  - SpatialAudit: floating 13 and sunk 0. Every zone shows the same 13: backdrop and Base.
  - SpatialAudit, other sections: clipping 393, rows 3 by name (PlacementLint-clean), mirrored 1
    (`NCrest`, wall architecture).
- Studio Play (patched WorldBuilders, Shared, SkyClouds and the new controller; restored afterwards):
  - the server built v22 with sanctum `9496bb53`, LintFails 0, 19 secret anchors;
  - the client loaded 50 controllers;
  - all 25 floater parts streamed in, and 3 of 3 sampled moved (up to 1.37 studs in 2.5 s);
  - sky clouds shown over the Sanctuary rect: 0, elsewhere: 10;
  - the console had no errors from this branch. A `rbxassetid://203785492` type mismatch was already
    there.

### Visual review (three iterations, opus subagents, Edit)

Images are in `C:/Noctivane/Sandbox/thaw-a-pet/sanctum-137-r2/iter1/`, `iter2/` and `iter3/`.

**Iteration 1: FAIL.**
- The hill read as a ziggurat.
- The floaters read as dark debris.
- Trees read as pale block piles with "rabbit ears", and the heart tree was too small.
- Snow lids sat on the crowns.
- Veins read as white road markings.
- The pond was hidden, a crept rock had a flat slab, and a lantern stood in front of the step.

**Iteration 2: MINOR/FAIL.**
- Fixed: the floaters, the ears, the lids, the pond and the lantern.
- Improved: the hill.
- Still failing: the gold read khaki or cream; the heart tree had white strips, cream strands and a
  mirrored crown; the veins were Neon dashes; the stair read centred; the west side was bare.

**Iteration 3: MINOR.**
- Fixed: the gold on the crowns and the gate, the heart tree's crown, strips, strands and buds, the veins,
  and the crept-rock slab.
- Improved: the stair (slanted from the path) and the west side.
- Owner points:
  - "No other pyramid": yes.
  - "More expressive and special": largely yes.
  - "Clouds": yes for zone props; the sky clouds were verified in Play.
  - "Too few elements": partly.

Best images:
- `iter3/hill.png`, shown beside `iter2/hill.png`;
- `iter3/heart_tree.png`;
- `iter3/hill_west.png`.

### Open items (round 2)

- **Transformed trunks, logs and the heart tree's trunk and root flares read khaki or cream** (medium).
  Deeper bark, for example #C8913A, is a one-line change to `Hallow.BARK`, but it is unverified. It was
  not done because the three iterations were used up.
- **The hill reads as stacked grey cubes up close** (medium), and **the stair still reads straight from
  the hill camera and the overview** (medium). Possible next steps:
  - rubble and snow on the rock tops;
  - a turn in the flight;
  - wedge parts for slopes.
- **Sparse snow** in the band between the hill and the entry pocket and along the far-west wall (medium).
  This is the zone-wide decor density (Scenery and Biome), not the landmark. The snow just inside the
  entry is the ice-block spawn clearing and must stay.
- **Smaller items:**
  - IceCluster6's flat pale crystal prisms read as unclear pale blocks from the path, and the crystal
    clusters' dark square bases read as plinths (medium/low; the shared `crystalBloom` prop);
  - teal cubes at the frontier;
  - reed sticks at a pond;
  - the heart tree reads peach in the distance haze (low).
- **Offline only:** 3 lilies or snowdrops overlap a boulder or a drift (low). Studio's layout differs.
- **Studio state.**
  - Done: `Workspace.World` is this branch's v22 build, not saved. `NV_Patch143` and round 1's
    `NV_Main137` are removed. `NV_Quarantine` is untouched.
  - Still in the place: `ServerStorage.WorldBuilders` and `ReplicatedStorage.Shared` are the place's own
    older copies (WorldBuilders v18, from before this round). A Play session rebuilds the world from
    them until Rojo syncs the integration branch.
- **Round 1's Studio items are resolved:** the patched WorldBuilders and the `NV_Main137` backup are gone.
- Phone and low-end checks are deferred (owner, 2026-12-08: desktop first).
