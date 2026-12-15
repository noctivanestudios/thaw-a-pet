# Spec rev 134: the railway leaves Amber for a Forge yard and a collapsed mine

Owner input `design/owner-input/2026-12-08-sounds-loadouts-forge-rail.md` item 3; decisions in
`design/DECISIONS.md` "spec revision 134"; spec `design/GAME_SPEC.md` revision 134 line and §7 Zones
landmark list. Branch `worktree-agent-aaf2ff746345f9e72`. World build version 17.

## What was built

- **Amber Quarry (2).** Removed: ore railway, level crossing, wall tunnel, buffer stop, cart, loading
  platform. Kept: the stepped quarry mound, its stairs and the mine mouth on the top tier. Added: an ore
  heap and a rock where the platform stood. `world/Biome.luau` no longer calls `Landmarks.crossing` or keeps
  decor and wall ledges off a tunnel (both removed).
- **Obsidian Forge (5)** (`world/Landmarks.luau` `BUILDERS.forge`; same 52-stud footprint; laid out in a
  local frame, x towards the path, z towards the entry, mirrored by `W` when the path lies on -X):
  - `Crag` (Architectural "obsidian crag"): eleven stepped Basalt masses, four boulders on the shoulders,
    snow on nine tops, icicles over the mouth, a lava pool in an uneven ring of four boulders with a crust.
  - `Mine` ("collapsed mine portal"): an opening of about 19 x 17.6 studs with a dark back, linings and
    ceiling; a 16-lump rubble scree up to two boards nailed across; a timber frame with the lintel
    snapped and half of it fallen; two broken pit props; a hanging miner's lamp (PointLight); an
    invisible `Seal` over the whole opening, so nobody gets in. In front: a derailed rusty cart on its
    side (empty tub and spilled ore towards the yard, one glowing lump) and two sleeper piles.
  - `Headframe` ("mine headframe"): a timber A-frame with a diagonal brace, back stays (one snapped), a
    tie, a crosshead and a spoked sheave with a hanging rope on the crag top. It is the mine's silhouette
    from the gate.
  - `Track` ("rail track"): `Landmarks.railLine` (Catmull-Rom through seven points, resampled by arc
    length). Rails every 3.5 studs with alternating width and height, `Walkway` "rail track", tops 0.86 and
    0.92. Sleepers every 2.5 studs, tops 0.42; near the mine some are skewed and one is missing. A buffer
    stop with a red-painted beam. Length about 59 studs, in a gentle S. It stays inside the footprint and
    more than 10 studs from the zone path, so there is no level crossing.
  - `Cart` ("cart on the track"): a loaded ore cart on the rail tops by the buffer stop.
  - `Smelter`: a stepped brick blast furnace (plinth, hearth, iron bands, shaft, throat, collar, flue with
    smoke). The tap hole is an orange core in a dark mouth (PointLight, embers), pouring over the plinth
    into a runner channel and a casting bed with three ingots. A timber ore bunker heaped with ore stands
    between the furnace and the track.
  - `Smithy`: an open timber shed with its back wall parallel to the track, 6 studs off the line.
    Corrugated rusty roof (ribs) and ridge; a brick back wall; a hearth with glowing coals (PointLight)
    under a hood; a chimney with smoke and bellows; coal; an anvil on a stump with a glowing bar; a quench
    trough frozen solid; a tool rack with two hammers and two tongs.
  - Five obsidian spires in two clumps of uneven size, and three slag heaps by the smelter.

## Part counts (Studio, Edit build)

| Area | Before (main v16) | After (v17) |
|---|---|---|
| Amber landmark | 186 | 120 |
| Amber zone | 1812 | 1763 |
| Forge landmark | 72 | 301 |
| Forge zone | 1631 | 1870 |

Forge landmark by model: Crag 38, Headframe 12, Mine 55, Track 61, Cart 10, Smelter 31, Smithy 48,
plus spires, slag and Encased slabs. Lights: 3 PointLights. Emitters: 3 (two smoke, one ember). World
total: +190 parts. Materials in the Forge: 7 (limit 8).

## Checks

- `node tools/rbx-check.mjs`: PASS (0 errors, 0 warnings).
- Offline DOM (`lune run tools/sim/run_specs.luau --dom`):
  - World.spec 32/32.
  - PlacementLint, Secrets, SecretsEngine, EmberMark and IceSpawn: 40 passed, 6 skipped (need Play).
  - Materials.spec: 3 passed, 2 skipped (no MaterialService offline).
- Studio Edit, worktree builders patched in through `build/patch134.rbxm`:
  - `World.ensure({strict = true})`: lint failures 0.
  - World, PlacementLint, Secrets and Materials specs: 59 passed, 2 failed. Both failures also fail on
    main's own builders in the same place, with the same messages (baseline run this session):
    - ALB-01 ember pit spots (birch, grotto, polar, sanctum, pine).
    - SEC-02 18 of 19 secret props (the hub's Snow Friend has no room).
  - The SpatialAudit grounding test (floating 0, sunk 0 in every area's Landmark and Dressing) passed.
- New test in `tests/World.spec.luau` replacing Amber's railway test:
  - Amber has no Track, Tunnel or Cart.
  - Forge has Crag, Mine, Track, Smelter, Smithy and Cart, each Architectural.
  - Every part except the zone's Encased slabs is inside the footprint radius.
  - Rails are walkways at the sleeper top, more than 10 studs from the path, and turn more than 20°.
  - The track starts in the mine and ends at the buffer.
  - The seal covers the opening, with at least 12 rubble lumps.
  - The smelter and smithy are within 16 studs of the rails.
  - There are 2 smoke emitters and at least 2 lights.

## Visual review (desktop; opus visual-review agents; images under `C:/Noctivane/Sandbox/thaw-a-pet/forge-rail-134/`)

| Set | Forge | Amber | Main findings |
|---|---|---|---|
| `before/` | 4-4.5 | 6-6.5 | furnace, kilns and spires were repeated dark boxes; no heat; Amber's rails were its only "quarry" cue |
| `after-iter1/` | 6.5 | 6 | mine small and hidden; tilted lava seams floated as sticks; every timber read as brick; flat orange roof |
| `after-iter2/` | 6.5 | 7 | painted crag read as a flat void; level lava strips read as painted lines; mine not readable from the gate |
| `after-iter3/` | 7.5 | 7 | textured crag and headframe fixed both; the lava pool read as a star, the headframe as a water tower, and the cart tub faced away (mirror bug) |
| `after-final/` | 8.0 | 8.0 | shippable, no blocking defect |

Best images for the owner: `after-final/forge_yard.png` and `after-final/forge_mine_high.png`.
`after-final/amber_high.png` shows that Amber's railway is gone.

## Open items (none blocking)

- Head-on from the mine camera, the tipped cart still reads a little like a dark panel.
- The railway is short (about 59 studs) and cannot be seen from the gate or the bend. The smelter hides
  most of the mine from the bend view.
- The portal lamp barely shows in daylight.
- The smithy ridge beam looks heavy, and small kinks show where rail lengths join.
- Amber's ore heap reads weakly from the path, and one Encased ice slab partly hides it.
- Not from this change: the Forge zone decor's lava pools (`Scenery` `lavaPool`) read as yellow stars from
  above; Amber's sand-disc path shows seam circles.
- Deferred (owner update 2026-12-08, desktop first): phone and low-end checks, meaning device views of the
  yard and the mine, and a frame-time check with three emitters and three lights in the Forge landmark.
- Not done: a Play-mode walk-through. Only the Edit build was checked; collision with the seal, the rails as
  walkways and the yard paths were not walked by a character.

## Revision 140: the mine in the side wall, the walk clear, Amber's adit, lanterns off the ledges

Owner 2026-12-08 (`design/owner-input/2026-12-08-dome-forge-cave.md`): "the cave must be in the side
wall; the smelter and the smithies a bit to the side, so they don't get in the way of walking to the
cave"; of the Amber mine mouth "fix this asset"; "the lanterns look sunk into the rock". Branch
`fix/dome-forge-cave`, world build version 20.

### What changed

- **Forge (section 5).** The free-standing crag is gone. `Crag` (`KeepClear`) is an outcrop of the wall's
  basalt against the side wall on the landmark's side (east, inner face x 120): cheeks, a hood, a brow in
  three pieces, two shoulders, chunky blocks half sunk into their fronts, two jags at the mouth's upper
  corners, snow on every top, icicles under the hood, boulders and a lava pool at the feet. Every top is
  at most `wallHeight - 5 - REACH_UP - 1.5` (20). `Mine` (`KeepClear`): a mouth 16 x 13.5 with a dark back
  1.2 from the wall face, linings and a ceiling, the timber frame (posts, a cracked lintel, its other half
  fallen, two boards), the scree, pit props, a lamp inside, the invisible seal, a brazier (light, sparks,
  smoke) left of the mouth, the tipped cart and sleeper piles beside the walk. The headframe stands on the
  brow, with a lamp under its crosshead.
- **The walk.** The landmark sets `Approach` (+x towards the path) and `ApproachFrom` (9 studs out of the
  mouth). `world/Biome` walks from there to the zone path and keeps dressing, vents and secrets off the
  12-stud corridor; `KeepClear` models also keep wall ledges and path-side decor away.
- **Railway.** From the scree's toe straight out along the walk, then curving towards the exit into the yard, past
  the smithy to the buffer stop by the smelter's bunker (91 parts, about 105 studs). The smithy (open to
  the track) and the smelter both stand on the line's exit side, off the walk.
- **Amber (section 2).** The sandstone box and black panel are gone: a knoll (stepped blocks and eight
  tilted rocks) holds a tunnel 4.8 wide, 5.5 high and 10 deep (floor, plank linings, ceiling, black back),
  three timber sets darker towards the back, a lantern (PointLight 10), rubble and planks, a braced portal
  and a seal behind the first set. The quarry's lamp stands clear of the portal.
- **Lanterns (`world/Biome`, exit gates).** 7 of 87 lanterns stood inside the end walls' foot ledges
  (coral, birch x2, pine, forge x2, polar exit gates: the ledges reach 4.65 out of the wall, the lamps
  stood 4 out). They stand 7.5 out now; 0 of 87 intersect.

### Part counts (Studio, Edit build v20)

| Area | Before (v19 in Studio) | After (v20) |
|---|---|---|
| Forge landmark | about 301 (rev 134) | 345 (Crag 43, Mine 62, Headframe 16, Track 91, Smelter 31, Smithy 48) |
| Forge zone | | 1847 |
| Amber landmark | 120 (rev 134) | 160 (Mine 58) |
| Amber zone | | 1803 |

Forge landmark: 5 PointLights (was 3), 5 emitters (was 3), 7 materials in the zone.

### Checks

- `node tools/rbx-check.mjs`: format, lint/types 0, compile 424 files 0 errors, rojo build ok.
- `lune run tools/sim/run_specs.luau --dom World.spec PlacementLint.spec Secrets.spec EmberMark.spec
  IceSpawn.spec`: 74 passed, 0 failed, 1 skipped. New or changed tests: the lantern intersection test,
  the Forge side-wall test (KeepClear, the dark back within 2 of the wall face, a cheek inside the wall),
  the walk test (5 lanes at 3.1-8 studs from `ApproachFrom` to the path), the Amber adit test, smoke 3.
- Studio Edit build (strict): LintFails 0, CoplanarLint 0 on the whole world, SpatialAudit lists no
  landmark part in Amber, Forge or Polar; oriented-box checks: crag blocks vs the timber frame, icicles,
  cart, brazier and lava 0; scree, props and brazier vs rails and sleepers 0; Amber rocks vs the tunnel,
  portal and lamp 0. The lantern check ran on the v19 world first: 7 of 87; on v20: 0 of 87.
- **Play walk** (Studio Play, the server world rebuilt from this branch, zones unlocked with the QA
  `setZone` command): the character started on the zone path at (-83, -2262.8) and `character_navigation`
  walked it to `ApproachFrom` (97, -2262.8), arriving at (96.3, -2263.4) with no stuck spot; then on to
  the scree's toe (102.2); pushing into the mouth stopped at x 104.9 (the seal); navigation into the mine
  found no route. Console: no errors; warnings only `[secrets] hub: no room for Snow Friend` (also in the
  v18 build the server made at Play start, so not from this change) and an asset type warning.

### Visual review (opus; `C:/Noctivane/Sandbox/thaw-a-pet/dome-forge-fix/` before, after1-3)

| View | Before | Round 1 | Round 2 | Round 3 |
|---|---|---|---|---|
| forge_eye (path) | 3 | 6 | 4 | 5 |
| forge_walk | | 7 | 6 | 8 |
| forge_mine | 4 | 7 | 6 | 7 |
| forge_mine2 | | | 5 | 7 |
| forge_high | 3 | 7.5 | 7 | 7 |
| amber_eye_far | 3 | 6.5 | 6 | 6 |
| amber_close | 2 | 8 | 7 | 7 |
| amber_close2 | | 7.5 | 6 | 5 |
| lamp_close | 1 | 9 | | |

Round 1 fixed the placement (cave in the wall, walk clear); round 2 thin face plates read as boards
(replaced by chunky blocks in round 3).

### Open items

1. From the zone path (about 190 studs) the mouth is hard to find: the headframe shows, the brazier and the
   headframe lamp do not carry that far in the haze. A bigger beacon (a tall smoke column, a lit marker
   without text) or a nearer cue on the walk would help.
2. The rails end at the scree's toe; no part overlaps them (checked), but up close the end reads as rubble on
   the rail ends. Ending the rails 1-2 studs earlier would separate them.
3. Amber close2: the knoll's front-left still reads as a flat panel from that angle; the lamp's white plinth
   (the shared `Props.lamp`) looks untextured.
4. The brazier's coals read as flat yellow blocks; the sparks are faint.
5. Deferred: phone and low-end views, a frame-time check with the extra lights and emitters.

## Revision 144: shaded ingots, a smoking shaft, the rails stopped short, the brazier

Owner 2026-12-08 (`design/owner-input/2026-12-08-forge-ingots.md`, screenshot
`design/owner-input/img/2026-12-08-forge-ingots.png`): "make the ingots prettier, some shading, I don't
know". With it, rev 140's open items 1, 2 and 4. Branch `fix/forge-polish` from Integration 10 (7cbd7c8),
world build version 23, offline only (no Studio: another agent drove it).

### What changed (`world/Landmarks.luau`, section 5 and two shared helpers)

- **Ingots.** New helper `ingot` (and `Landmarks.INGOT`): a trapezoid bar, a block for the top (0.86 x
  0.48 x 2.5) and two wedges on its long sides out to a 1.3 foot, a shade darker; SmoothPlastic with
  reflectance 0.2, gold and bronze (#D6A23C, #C99234, #E0B24E, #B9823A). On the casting bed: Ingot1 and
  Ingot2 side by side, Ingot3 across them (on their tops), Ingot4 apart and turned. Ends are square on
  purpose (end wedges leave notches at the foot corners).
- **Mould and runner.** The runner (5.3 long now) ends in an iron `Mould` on the ground; `Molten` (Neon)
  sits just over its rim under three tilted `MouldCrust` plates. The runner: a dark bed, a `RunnerCore`
  Neon strip 0.5 wide, `RunnerCrust` banks tilted up to the curbs, two `RunnerFloe` plates. The bed
  moved 2 studs out, behind the mould (6 x 4.6).
- **Far cue.** `Headframe.Shaft`: a dark hole in the brow's snow in a timber collar (two sills, two cross
  pieces) between the headframe's legs, with the `plume` emitter (named `Smoke`): one thin dark column,
  rate 3, lifetime 9-12 s, speed 5-6.5, size 2.6 -> 10, leaning 0.25 away from the wall. The brazier's
  smoke moved here. `Mine.Smoulder1-3`: three Neon lumps in the scree's crest behind the boards.
- **Rails end.** The rails begin half a stud past the old second resampled point (rail names start at
  `_2`); ties before that point are dropped. `Track.MineStop*`: a sill, two posts, a bumper beam and two
  struts, all timber, between the scree's flanking lumps. Everything after the first rail length is
  unchanged.
- **Brazier.** `BrazierCoal1-6` (dark SmoothPlastic, each tilted its own way) and `BrazierEmber1-4`
  (Neon, deep orange in the gaps, the hot one on top); the light on Ember1, upward sparks (rate 9, size
  0.3, speed 3-6) on Ember4. The `sparks` helper takes `up`; the tap hole keeps its sideways embers.

### Counts (offline build, `lune` world_env)

| | Before (7cbd7c8) | After |
|---|---|---|
| Forge landmark parts | 343 | 378 |
| by model | Crag 41, Headframe 16, Mine 62, Track 91, Smelter 31, Smithy 48, Cart 10 | Crag 41, Headframe 21, Mine 72, Track 92, Smelter 50, Smithy 48, Cart 10 |
| PointLights | 5 | 5 |
| Emitters | 5 (3 smoke, 2 embers) | 5 (3 smoke, 2 embers) |
| Materials (zone) | 7 | 7 |
| Forge zone parts | 1893 | 1928 |

Studio counted 345 for rev 140 (the offline Random differs); expect about +35 there too.

### Checks (offline)

- `node tools/rbx-check.mjs`: format ok, lint/types 0 errors 0 warnings, compile 427 files 0 errors, rojo
  build ok (PASS).
- `lune run tools/sim/run_specs.luau --dom World.spec PlacementLint.spec WorldLimits.spec Secrets.spec`:
  68 passed, 0 failed, 0 skipped (baseline on 7cbd7c8: 68 passed, 0 failed). Includes PlacementLint on
  the built world, CoplanarLint on the world's structure and decor, the Approach walk (5 lanes at 3.1-8
  studs from `ApproachFrom` to the path), the reach test and the R13 world limits.
- The clearance numbers and part counts came from two throwaway Lune probes on the offline build (not
  committed; `tools/sim/world_probe.luau` shows the pattern).
- Clearance probe (oriented boxes, offline build): the mine stop 0.5+ off every rubble lump; the first
  rails and ties 1+ off; the shaft collar clear of the headframe's beams; the brazier clear of the rest of
  the mine; the smoulder lumps clear of the boards, lintel, lamp, back and ceiling; the new smelter pieces
  0.3+ off every landmark part outside the smelter; the stacked ingots touch face to face only.
- `tests/World.spec` (Forge test): both rail ends 1+ outside every rubble box, every stop corner 0.5+
  outside, the stop within 3 of the rail ends; three smoke emitters, one on the shaft; four or more
  ingots, none Neon, each with reflectance and two side wedges; the mould, molten top, crust, runner core
  and banks present, the runner not Neon; brazier coals not Neon, fewer embers than coals, sparks up.

### Studio checklist (coordinator batch)

1. **Ingots close-up** (camera 6-8 studs from the casting bed, about 30 degrees down): the four bars read
   as gold and bronze ingots with lit tops and darker slopes, not flat yellow; the stack sits face to
   face (no gap, no clipping); the mould's molten top glows orange between dark crust plates; the runner
   reads as a glowing strip between dark banks, not a flat bar. Check from both sides of the bed.
2. **Path view toward the cave** (on the zone path at `ApproachFrom` + about 190 studs, eye height): the
   smoke column over the headframe is visible above the wall top through the haze and points at the
   mine; the warm glow in the mouth shows. Compare with rev 140's `forge_eye` (score 5).
3. **Rails end** (walk view from `ApproachFrom` and close to the stop): the rails end at the timber stop,
   clear of the rubble (no lump on or over a rail end); the stop does not float or clip the flanking lumps.
4. **Brazier** (close, 5-8 studs): chunky dark coals with deep orange gaps and sparks flying up, not
   yellow blocks; the light still warms the mouth.
5. **High view of the mine** (`forge_mine_high`): the shaft collar sits on the brow's snow between the
   headframe's legs, the column rises clear of the headframe's beams.
6. Strict build: `World.ensure({strict = true})` LintFails 0, CoplanarLint 0 for the Forge;
   SpatialAudit no landmark entries. Frame time with the column's ~35 live particles (desktop; phone
   deferred).

### Open items

1. Not seen in Studio yet: every visual claim above is by construction and the offline probe; the
   coordinator's Studio batch runs the checklist.
2. The ingots' ends are square (an extruded trapezoid); if the close-up reads as a prism rather than an
   ingot, end bevels need corner pieces (CornerWedgeParts with a mirror-safe rotation) or a mesh.
3. Reflectance 0.2 under the cold grade may pale the gold; tune the colours or the reflectance in Studio.
4. Whether the plume reads at 190 studs depends on the haze; if it is lost, raise its rate or darken it
   before adding emitters.
5. Still open from rev 134 and 140: the tipped cart head-on and the smithy ridge (rev 134), Amber's knoll
   panel (rev 140, not this branch), phone and low-end views, a frame-time
   check (5 lights, 5 emitters, the plume's ~35 live particles).
