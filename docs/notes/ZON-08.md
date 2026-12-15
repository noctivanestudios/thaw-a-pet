# ZON-08 notes: the slick sheets in the world (world side)

GAME_SPEC R32 (rev 39, rev 73 mechanism), built offline by the Spawns agent on 2026-12-05 (branch
`worktree-agent-af0ff856d3ea35f82`, no Studio). The runner and player sides (AC2, AC3) are the
Runners agent's (`docs/notes/RUNNERS-73.md`); this note covers the hooks that note asked for.
Feature status is unchanged (the coordinator runs `game-plan`).

## What was built

- `world/Biome.luau`: in a zone with the mechanic (Polar), `SlickLogic.forZone(field)` (the layout
  the server and every client already use) is built into a folder `Slick` beside the IceField: one
  Model `SlickIce<i>` per sheet (PropKind `SlickIce`), one upright Ice cylinder per lobe
  (`SlickLogic.parts`, tops 0.3 studs + 0.04 per lobe), pale `#CFEFFF`, Reflectance 0.2, CanCollide
  on, no shadow. Ground patches that touch a sheet are dropped (they flickered against the lobes,
  CoplanarLint); decor centres keep 6 studs off a sheet, and any decor model whose footprint still
  touches one (a cluster member) is removed.
- `world/PlacementLint.luau`: `Slick` is a decor folder, so the sheets pass the organic lint like any
  prop. `World.BUILD_VERSION` 15 (installed worlds rebuild).
- `Logic/IceSpawnLogic`: `Field.onSheet(p, radius)` and the refusal reason `"slick"`;
  `Systems/Ice.start` sets it from `SlickLogic.blocks` once the zone's `Slick` folder holds sheets.
- `Config/Notes` MECHANICS `slide` and `slick` are true: "catch a sliding pet" and "catch a pet on
  slick ice" are live. `Notes.spec` now derives the hidden notes from the flags.

## Studio checklist (coordinator)

Engine specs: `World.spec` (now includes "ZON-08-AC1 Polar slick sheets"; the installed-world lint
test checks the live build), then `Slick.spec` and `Escape.spec` (the Runners agent's).

1. `rojo serve`, Play: the world rebuilds (BUILD_VERSION 15). Walk into Polar: 3-5 pale ice sheets
   of overlapping discs, none on the path, the landmark or by a gate; no decor or ice block on one.
2. Desktop, player eye and an elevated view: the sheets read as polished ice, not water and not a
   floor texture; no flicker at their edges (CoplanarLint passed offline).
3. Phone 667x375: the same views; the sheet edge is readable against the snow.
4. Walk, turn and stop on a sheet for 5 minutes (ZON-08-AC3, Runners note step 7): drift, no server
   correction. Chase a Snow Penguin across a sheet: belly slide.
5. Field Notes, Polar: "catch a sliding pet" and "catch a pet on slick ice" show and progress.
   Screenshots go to a visual-review subagent (opus, high).

## Ready-to-paste evidence

- `--evidence "ZON-08-AC1=World.spec 24 passed (lune --dom, <commit>): Polar builds 3-5 SlickIce sheets 30-60 across from SlickLogic.forZone in the Slick folder, every lobe inside the IceField, collidable, Ice not Glass; placement lint and CoplanarLint pass; no decor on a sheet; IceSpawnLogic.reject refuses a sheet spot as slick and a full zone of 42 blocks fits beside the sheets; engine part (live world) pending Studio"`
- `--evidence "ZON-08-AC4=Notes.MECHANICS slide and slick true (<commit>); Notes.spec passes with both notes live; the visual part (sheets read as ice at phone size, belly slide) pending Studio screenshots"`
