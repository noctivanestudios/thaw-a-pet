# RAR-01 notes: rare rest, with a beacon

GAME_SPEC R35 (rev 55), §3 and §4 Rare rest, §8 Rare beacon, §12. Built offline by the Spawns agent on
2026-12-05 (branch `worktree-agent-af0ff856d3ea35f82`, no Studio). Choices: `design/DECISIONS.md`
"Spawns agent build". Feature status is unchanged (the coordinator runs `game-plan`).

## What was built

- `Config/RareWindows`: the rare tiers (Legendary to Divine), the RareRested period (600 s), the
  beacon look (max 3, 60 studs, widths) and the comet column colour. Ranges stay in
  `EconomyData.rare` (unchanged), checked at load by `Logic/RareLogic`.
- `Logic/RareLogic` (pure): clocks (shared + own per tier), `newClock` (start rests: shared 0-30 min,
  own 0 to the tier's minimum), `isOpen`/`resting`, `spawned` (whole-second uniform rests that only
  move a clock later), `zero`, `restText` ("at most 1 per zone every 30-60 min", "... 1-2 h"),
  `coreEvent` (COR-01: random contributor order, at most one rare, Titan fallback) and `nearest`.
- `IceLogic.rollClass(..., opts)`: `opts.resting` tiers weigh 0 (drawn from the full weights, a
  resting pick redrawn from the open ones: the zeroed odds, the same draws when nothing rests);
  `fitTier` and `SpeciesConditions.fitTier/apply` never pick a resting tier.
- `Systems/RareRest`: per-zone clocks in server memory only; `roll` (every shared refill, the first
  fill with every rare tier resting, comets); the rest starts at roll time; `RareSpawn` per rare shared
  spawn and `RareRested` per zone and tier every 10 min (allowlisted in `Analytics.CUSTOM`). Exempt
  by construction (they never call it): QA blocks, Embers, re-frozen blocks.
- QA (Studio + allowlist, registered by `Systems/Comets`): `rare open <zone>` ends the zone's rests,
  `rare roll <zone>` forces its next shared roll to a Legendary (Large, else Titan or Core: Coral's
  Legendaries need a Titan), `rare state <zone>` lists open tiers (never a clock).
- Client `RareBeaconController` (order 57): a Legendary-or-rarer zone or comet block carries a column
  in its rarity colour, 60 studs, for the players in that zone; at most 3, nearest first; no text.
  Fixes R5 (Studio round 5: near-white and thin on the phone at 150-188 studs): normal blending at
  Brightness 1 over a darker same-hue rim, at least 0.03 rad wide (`RareLogic.beaconLook`); Low effects
  draws the same two beams static and straight (`docs/notes/FIXES-R5.md`).
- Bestiary: `AlbumLogic.chanceOf` adds `rest`, `AlbumLogic.chanceLine` appends it ("0.12% of new
  blocks in Coral Tide, at most 1 per zone every 30-60 min"); `BestiaryController` calls it.

## Studio checklist (coordinator)

Engine specs: `Rar01.spec` (AC2, AC3, AC4 comet, AC6 analytics), `Wth02.spec`, `Soc02.spec`.

1. Play, run `Rar01.spec`. AC3 reads the first fill recorded at server start, so run it on a fresh
   Play session.
2. AC5: `rare open pine`, `rare roll pine`, wait for a Pine refill (crack a Large); QA a Mythic block in
   Forge (`rare open forge`, then a shared QA spawn with no owner). Two clients in each zone, Low effects off and on:
   screenshots from the zone entry and from 150 studs; the column shows in the rarity colour, thin with
   Low effects, at most 3, nothing in the HUD.
3. AC6: Bestiary at research level 4, open a Legendary and a Mythic entry on desktop and the 667x375
   phone: the chance line ends with the rest and wraps cleanly; a Common entry is unchanged.
4. `[analytics]` lines in the Studio output: `RareSpawn` once per rare spawn, `RareRested` after 10 min.

## Ready-to-paste evidence

- `--evidence "RAR-01-AC1=Rar01.spec (lune --dom, <commit>): 10,000 simulated hours per zone, a Large/Titan/Core roll every second (event skipping): no two rare spawns under 30 min, no tier under its minimum, shared and own rests uniform (chi-square < 21.67, 10 bins), fresh clocks in range; all rare tiers resting: Large 52.6/36.8/10.5, Titan 62.5/37.5, Core Epic 100 % in every zone, sampled within 3 points"`
- `--evidence "RAR-01-AC3=Rar01.spec unit (lune --dom, <commit>): first-fill rolls with every rare tier resting give no Legendary-or-rarer prize in any zone or class (with night and Aurora species allowed); engine part (RareRest.firstFill) pending Studio"`
- `--evidence "RAR-01-AC4=Rar01.spec unit (lune --dom, <commit>): coreEvent with 6 contributors over 3,000 events: at most one rare, none while the lobby rests (Titan fallback), the first rolled starts the rests, order uniform; a comet-style roll obeys and starts the zone's rests; engine comet test pending Studio"`
- `--evidence "RAR-01-AC6=Rar01.spec unit (lune --dom, <commit>): rest lines 30-60 min, 1-2 h, 2-4 h, 4-8 h, 6-12 h; Common to Epic lines unchanged; every zone table sums to 10000 hundredths; analytics part pending Studio"`
