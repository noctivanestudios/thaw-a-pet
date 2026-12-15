# Fixes R5: Studio round 5 defects (main 4dbf675)

Fixes R5 agent, 2026-12-05, branch `worktree-agent-a583b454f57b85035`, offline (no Studio). Evidence:
`C:/Noctivane/Sandbox/thaw-a-pet/studio-2026-12-05-r5/evidence.txt`. Feature status unchanged.

## What was fixed

1. **World.spec Polar lint, `LintFails = 4` (ZON-08).** `world/PlacementLint` boxed a model with
   `GetBoundingBox`, which follows the pivot's whole rotation. The engine gave each slick sheet a pivot
   turned like its lobes (cylinders, 90 degrees about Z), so the box's Y axis lay flat and 0.3-stud
   sheets read "sunk 13.9-20.0 studs". Offline the DOM boxes an unset pivot on world axes, so it passed.
   Fix: every entry's box is upright, turned only by the pivot's yaw (`uprightBox`); `minY` is the
   parts' lowest world point. Same numbers as before for every upright pivot. Tests: PlacementLint.spec
   probe (turned pivot: grounded; 2 studs down: `sunk 1.90`; 1 up: `floats 1.10`) and World.spec ZON-08
   (sheets with the engine-like pivot pass, pushed 2 studs down every one fails). Both fail on the old
   lint; on the old lint World.spec also reproduced `LintFails = 4` exactly.
2. **SeamMechanics engine test `false:args` (ZON-05/ZON-09).** The test, not the server: its forged
   inner-line report reused `seq = 1` after the refused shell report had taken it, and `Ice.onUpdate`
   refuses a repeated seq as `args` (anti-replay, unchanged since ICE-02). The test sends `block.seq + 1`.
3. **Shell/Rite chip tag ~1.5:1.** `Theme.chipMark` = palette text on palette panel (about 10:1),
   `Theme.contrast` (WCAG); `IceController` draws the tag with them. SeamMechanics.spec checks the
   ratio (>= 4.5; the old pill < 2) and that the chip source uses the tokens.
4. **`slickAccel` stale on the client.** Every StateSync is the whole `Sync.snapshot`, but
   `ProfileController` merged it, so a key the server stopped sending kept its value (`slickAccel`,
   also `vipDaily`, `festivalUntil`, `huddles`). New pure `Logic/StateMirror.apply` replaces in place.
   Consumers checked: all read those keys with type checks and handle nil (they are nil on a fresh
   join). StateMirror.spec pins it and gates the assumption (one StateSync sender, the snapshot; no
   client code writes into the mirror).
5. **FollowLayout 433 fit checks vs 400.** Not the pets merge: 19 200 random mixes on each side of
   c1ecc27 give median 53/51, P99.9 235/287, worst 469/455. Studio drew other mixes because Roblox's
   `Random` and lune's stream differ. The spec now draws its mixes from its own stream (same sets in
   Studio and lune) and bounds fit checks at 600 (worst seen plus headroom); frame time stays bounded
   by the 2 ms slices (FRAME_MAX), unchanged.
6. **RAR-01 beacon near-white and thin at 150-188 studs.** Additive blending and Brightness 2 clipped
   gold to white (and passed the bloom threshold). Now: normal blending, Brightness 1 (breathing 0.85-1),
   one colour along the column, a darker rim beam of the same hue behind the core, and widths from
   `RareLogic.beaconLook` (never under 0.03 rad, about 8 px on the phone). Low effects: the same two
   beams, static and straight. Budget: 3 beacons x 2 beams. Rar01.spec AC5 unit: every rare colour and
   the comet colour, full and Low, >= 7.5 px at 150 and 188 studs, rim on four bright skies >= 3:1, core
   in rim >= 3:1, core on a night sky >= 3:1.

## Studio re-check (coordinator)

1. Engine specs: `World`, `PlacementLint`, `SeamMechanics`, `FollowLayout`, `Rar01`, `StateMirror`
   (`QA:Invoke("runTests", uid, name)`). Expect World 0 lint fails with `LintFails = 0` on the installed
   world (BUILD_VERSION unchanged: only the lint changed), SeamMechanics engine test `true:nil` for the
   inner report, FollowLayout fit checks <= 600 and the same counts as lune prints.
2. Polar: the sheets still read as before (no builder change); `World.lint` in the server output clean.
3. Coral `shellBlock(uid)` and Sanctuary `thawBlock(uid, "large")`: the Shell / Rite tag is a dark
   glacier pill with ice-white text, readable at 18 px on desktop and the 667x375 phone; 12 px gap to the
   class badge unchanged.
4. Sure-foot: follow a Sure-foot pet, then Store it; without rejoining read
   `ProfileController.state.slickAccel` on the client (nil) and drive on SlickIce2: deep-in-sheet
   |dv|/dt back to the free-player limit, not 40.
5. RAR-01-AC5: `rare open pine`, `rare roll pine`, crack a Pine Large; phone 667x375 from the zone entry
   (~188 studs) and from ~150 studs on a bright sky, Low effects off and on: a gold column with a darker
   edge, clearly gold, not a white hairline; `RareBeaconController.state().widths` shows the base width
   growing with distance (about 5.6 studs at 188). Near (10-20 studs) the column is 2.6 studs (Low 0.6)
   wide. Night: still reads. Two clients: at most 3 beacons each. Screenshots to a visual-review
   subagent (opus, high).
