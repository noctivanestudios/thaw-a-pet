# Spec rev 135: the Polar Observatory becomes a walk-in building

Owner, 2026-12-08 (`design/owner-input/2026-12-08-sounds-loadouts-forge-rail.md`): "І зроби красивішу
обсерваторію. Аби це була реальна повноціна будівля, у норм маштабі, і з інтерв'єром всередині". Decided
while the owner was away, revisit. Branch `worktree-agent-a43c3b52943a7ae25`. Decisions:
`design/DECISIONS.md` "spec revision 135".

## What was built (world/Landmarks.luau section 7)

The landmark is laid out in its own frame (`Landmarks.observatoryFrame`). The door faces the zone path,
turned 30 degrees towards the entry. Constants are in `Landmarks.OBS`. Footprint radius: 50, unchanged.

- **Hall** (`Observatory`, Architectural):
  - A rock foundation (r 21, top 1.6) and a wooden floor (r 17.9, top 1.9).
  - A 12-sided warm-stone drum: outer apothem 19, 1.6 thick, walls to 17.6. Odd panels sit 0.06 higher,
    so neighbouring corners never share a plane.
  - Pale stone pilasters on 8 corners. There are none beside the door, where the porch roof covers the
    corners, and none where the wing joins.
  - The door opening is 7 x 9.9, with a stone lintel and a threshold.
  - Glazed windows with snowy sills on panels 2, 5, 7 and 10.
  - A cornice with uneven snow.
  - The dome: 11 columns x 3 rings of navy panels in two blues. Column 1 is left open as the slit and has
    brass rails along it. A cap and a brass finial sit on top.
  - Three wall charts hang inside: constellations, a world map and planets.
  - Tags: `Indoor` with `IndoorRadius` and `IndoorTop`.
- **Telescope** (PropKind):
  - A slim iron column on a stone foot, with a brass band, an iron cap, a brass turntable and a fork
    mount.
  - The brass tube is tilted 35 degrees and pivots 15.8 studs up. It leans out through the slit and
    carries a dew shield, a glowing lens, bands, a focuser, an eyepiece and a finder.
  - The tube parts do not collide.
- **Gallery** (Architectural): a stone dais with a timber deck (top 6.4), reached by four 0.9-stud steps.
  It has rails on two sides, a stair post and a handrail. A stool stands by the eyepiece, which is at head
  height.
- **Interior props** (PropKind, `Indoor`; no frost caps):
  - A desk with books, an open book, an astrolabe and a lamp with a light, and a chair.
  - A bookshelf, a map cabinet with scrolls and a globe.
  - A map table with a star chart and a brass orrery.
  - A stove with a glowing door and a light (shadows on). Its pipe runs into the wall through a collar.
  - A wood box, an armchair facing the stove on a red rug, and a round rug at the door.
  - A longcase clock and a floor lamp with a light.
  - Furniture is painted SmoothPlastic.
- **Porch** (Architectural):
  - A rock floor and two steps (tops 0.62 and 1.23), timber posts on stone footings, and a beam with
    plates into the wall.
  - A 30-degree pitched roof with snow, a snow ridge and icicles, and timber gables.
  - Two door leaves stand open, with grooves, straps and handles.
  - A hanging lantern with a light.
- **Approach** (Architectural): stone paving of two flags per row from the steps out to the snow. Every flag
  is a `Walkway`.
- **Wing** (Architectural), the keeper's wing:
  - Stone walls on a rock plinth under a 35-degree roof with snow and a snow ridge, plus icicles.
  - A rock chimney with smoke, a lit window with mullions, and a closed store door with a step.
- **Scatter**: drift clumps against the foundation, ice shards in two uneven clumps behind, and snow pines
  on the front left and right. A log pile stands by the store door.
- **World/Biome hooks** (Landmark attributes; other landmarks set none):
  - `EncaseFrom` 34 and `EncaseAway`: the ice slabs stand only in one sector behind on the right.
  - `Approach`: dressing in a 12-stud corridor from the door to the zone path is removed.
- **Weather**: `WeatherController` stops the snow, gust and streak emitters while the camera is inside an
  `Indoor` model.
- **Secrets**: the Polar star stone (Star Stones step 3) now prefers the back right outside the foundation.
- World `BUILD_VERSION` 18.

## Part counts

| Area | Before (main v16) | After (Studio Edit build, v18) |
|---|---|---|
| Polar landmark | 80 | 417 |
| Polar zone | 1718 | 2053 |

For comparison, the same Studio session's main world (v16) has landmarks of 72 to 368 parts (birch 368) and
zones of 1631 to 2544 parts. Rev 134 brings the Forge landmark to 301. The observatory is now the
largest landmark, and the polar zone is in the middle of the zone range.

Lights and effects in the polar landmark:
- 4 PointLights: the desk lamp, the stove (the only one that casts shadows), the floor lamp and the porch
  lantern.
- 1 smoke emitter, on the wing chimney.
- Neon: the lamp bulbs, the stove fire, the lantern core, the wing window, the telescope lens, the chart
  stars and the orrery sun.

## Checks

- `node tools/rbx-check.mjs`: lint/types 0 errors, 0 warnings, and the rojo build is ok. StyLua flags only
  `tests/Loadouts.spec.luau`, which this branch does not touch. It comes from Integration 9, commit
  15361f1.
- Offline specs (`lune run tools/sim/run_specs.luau --dom`):
  - World, PlacementLint, Secrets and Materials: 60 pass, 0 fail, 2 skip (no live world offline).
  - Weather, Sky, EmberMark, IceSpawn, RunnerGround and SecretsEngine: 36 pass, 0 fail, 7 skip (need Play).
- `node tools/game-plan.mjs validate`: 103 features, 0 warnings. `guard`: requirements unchanged. There is
  no plan feature for this revision, and `spec_revision` stays 138.
- Studio Edit, from the round-3 builders via a temporary rbxm patch:
  - Strict build: `BuildVersion` 18, `LintFails` 0.
  - World, PlacementLint, Materials and Secrets specs: 60 pass, 2 fail. The 2 failures also fail with
    main's builders and main's World.spec in the same session, so they are not from this branch:
    - ALB-01: the ember pit spots are 4.8 to 5.9 studs from Path1 in birch, grotto, polar, sanctum and
      pine.
    - SEC-02: 18 of 19 secret props. The hub has no room for the Snow Friend.
  - The new rev 135 test passes in Studio.
- SpatialAudit, Studio, round-1 build: 0 floating and 0 sunk. It lists 14 clipping candidates, all snow
  drifts banked against the foundation, which is intended. It was not re-run on the round-3 build; the
  strict PlacementLint build was.

## Visual review (desktop; opus visual-review agents; images under `C:/Noctivane/Sandbox/thaw-a-pet/observatory-135/`)

Fixed cameras: `ext_eye` (player eye on the path), `ext_high` (elevated 3/4), `entrance`, `ext_back`, and
inside `int_door`, `int_slit` and `int_cosy`. Studio Edit, daylight. Scores are out of 10.

| View | before | round 1 | round 2 | round 3 |
|---|---|---|---|---|
| ext_eye | 3 | 7 | 7.5 | 8 |
| ext_high | 4 | 7 | 7.5 | 7.5 |
| entrance | 2 | 7 | 8 | 8.5 |
| ext_back | 4 | 5 | 6 | 6.5 |
| int_door | - | 7 | 7.5 | 8 |
| int_slit / int_gallery | - | 4 (gallery) | 7.5 | 7.5 |
| int_cosy | - | 7 | 6 | 7 |

Main fixes between rounds (details in `docs/LESSONS.md`):
- **After round 1**: the furniture, door leaves and gables are painted SmoothPlastic. TP_Wood on small
  parts read as red brick.
- **After round 2** (the round-3 reviewer confirmed each fix against the round-2 images):
  - The walk is paved as uneven rows of two flags. It no longer reads as a ladder.
  - The roofs have snow ridges.
  - The pier is an iron column with a brass band on a stone foot.
  - The pilasters stand on 8 corners.
  - The stove pipe ends in an iron collar in the wall.
  - The armchair faces the stove.
  - A longcase clock was added.
  - The ice slab sector is turned 40 degrees off the back axis, so the slabs no longer stand as a mirrored
    pair.
  - The approach corridor clears a stray rock cluster and a lone block from the walk.

Best images:
- Exterior: `C:/Noctivane/Sandbox/thaw-a-pet/observatory-135/after-iter3/entrance.png`
- Interior: `C:/Noctivane/Sandbox/thaw-a-pet/observatory-135/after-iter3/int_door.png`

Round-3 verdict: shippable at about 8/10 on desktop, with no blocking defects. The night view in Edit
(round 1) showed the day lighting, because Edit does not run the day cycle. Night inside the hall has not
been judged yet.

## Play walk (Studio Play, round-3 builders, worktree WeatherController swapped in)

Setup:
- Polar unlocked with `setZone`, and the weather set to snowfall with the `weather` command.
- The character was placed beside the hall with `secretGo` on the polar star-stone anchor. It starts
  outside the foundation.

The walk used `character_navigation`, in hall-frame coordinates:
1. The walk's far end (0, -44).
2. The porch (0, -24).
3. Through the door (0, -14.6).
4. Around the hall: left (-5.6, -9.6), back (-4.1, 8.2) and right (10.5, 3.7).
5. The stair foot, then the deck. The root part was 9.4 up, 3 above the deck top of 6.4.
6. Back down to the stair foot and out to the walk's far end (-0.5, -43.5).

Every move succeeded. The humanoid was Running at every check, with no stuck spot.

At the first deck target, the character stepped onto the stool beside the eyepiece (Climbing, standing on
the seat). It walked off it again normally. From the stool, the eyepiece is 0.6 studs above the head.

Camera: Custom. Inside the hall it stayed in the hall, 5 to 17.7 studs from the axis. No camera errors.

Indoor snow:
- In this Play session, main's client bootstrap stopped at `CollectionController` (see Open items), so no
  controller started on its own.
- The worktree `WeatherController` was started by hand on the client with `init()` and `start({})`.
- Snowfall rate: 210 outside (camera 38 studs from the axis), 0 inside (camera 5 studs from the axis), and
  210 again outside.

Console: no error from the world, the observatory or the weather controller. The other lines were:
- The `CollectionController` compile error (see Open items).
- `rbxassetid://203785492` "Asset type does not match", 3 times.
- The known missing Snow Friend anchor (SEC-02).

Studio was restored afterwards:
- Main's WeatherController, WorldBuilders and Tests are back.
- The patch folders are deleted.
- Main's world was rebuilt in Edit: v16, lint 0, polar landmark 80 parts.
- The place was not saved.

## Open items

1. **Not from this branch, a blocker for whoever owns it:** `src/client/Controllers/CollectionController.luau`
   no longer compiles. The error is "Out of local registers ... exceeded limit 200" (its top-level chunk has
   more than 200 locals).
   - It fails in main (lune compile: line 1737 `openRename`), in Studio Play (line 1751 `selectAll`) and on
     this branch, which includes Integration 9 (line 1381 `refresh`).
   - The client bootstrap requires the controllers in one loop, so the whole client stops there: no HUD
     and no weather.
   - `rbx-check` does not catch it: luau-lsp does not check register limits. A `luau.compile` step in the
     check would.
2. The back of the drum still reads plain from far away (`ext_back` 6.5). Darker or stronger pilasters,
   or a log stack or barrel against the back wall.
3. The armchair and rug group sits near the back. Moving it to the room's centre, or adding a side table
   with a mug, would make the room feel cosier.
4. The bottom end of the tube shows just under the pier cap and reads as passing through it. The tube
   parts do not collide, so this is visual only.
5. The paved walk ends in open snow; a snow path could join it to the zone path. Its corridor is already
   clear of decor.
6. Small items:
   - The back window has no glazing bars.
   - A dark flat plate on the snow to the right of the base (zone dressing), not yet identified.
   - A thin white line on the inner wall right of a window, also unidentified.
   - The snow cap at the roof apex.
   - A stepped notch at the top of the slit.
   - Smoke haze seen through the slit.
   - Thin white lines on the floor in Edit shots, probably the Studio grid; check them in Play
     screenshots.
7. Pine trunks still read as brick at distance. This is the global Scenery TP_Wood, not this landmark.
8. Deferred: phone and low-end checks, a night check inside the hall and a SpatialAudit on the final
   build.

## Revision 140: the dome's facets (owner 2026-12-08, "the textures on the roof overlap each other")

- **Cause.** Each ring was built from rectangles as wide as the ring's foot, and each ring ran 0.3 studs
  into the next. A facet on a sphere narrows towards the top, so every rectangle's top corners stood out
  past its neighbours as triangles, and the overrun put two panels in one place at every joint (the
  seam line round the middle in the owner's screenshot). CoplanarLint missed it: the panels crossed at an
  angle, and the lint skips wedges.
- **Fix (`world/Landmarks.luau` section 7, `OBS.DOME_BANDS`, `OBS.DOME_T`).** Each facet is the exact
  trapezoid between two ring edges on the sphere: a rectangle as wide as the top edge plus two
  right-angled wedges out to the foot's corners, 0.8 thick, extruded inwards only. Rings meet edge to
  edge; convex joints cross only inside the shell. The crown above 72 degrees is 12 triangles (wedge
  pairs, `DomeCrown{j}`) meeting at a brass collar, post and ball. The slit column stays open (no
  `Dome{SLIT}_` part); its brass rails overhang the slit edge by 0.15, off the facets' planes.
- **Parts.** Dome 42 -> 132; polar landmark 417 -> 507, Polar zone 2143.
- **Checks.** CoplanarLint 0 on the whole world (Studio build v20); the World.spec observatory test
  (no dome part through the tube, a clear walk in, no part in the slit column) passes.
- **Visual review (opus, `C:/Noctivane/Sandbox/thaw-a-pet/dome-forge-fix/`).** Before: dome_owner 3,
  dome_high 3, dome_slit 3, dome_inside 2 ("panels cut into each other, triangular slivers at the ring
  joints"). After (round 1, no changes needed later): dome_owner 9, dome_high 9, dome_slit 8.5,
  dome_inside 9: facets edge to edge, no slivers, overlaps or light leaks, the crown closes under the
  finial. Minor: the rails' lower ends are not capped at the drum.
- **Open.** A mesh dome would cut the part count; CoplanarLint could learn wedge faces (measure the
  world-wide impact first: snow drifts and roofs use wedges).
