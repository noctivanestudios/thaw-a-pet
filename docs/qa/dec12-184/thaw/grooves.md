# Cleared ice on a partial line | 13 December 2026

A partial cut should read from either end, even on a bend over the pet. The blue part has been cleared. Only the bright section still needs heat. Finishing a whole line removes it with the chip.

## Before and after

[Same star, old on the left and new on the right](r31-compare.jpg). The original translucent strips overlapped at the corners. Their displaced glints switched sides, and the round joints disappeared as the line cooled. Build a9fbad81 keeps the opaque blue bed and the thin, matte glint centred through each bend. The existing discs follow the same width and cooling curve as the straights. The contact calculation still uses only straight pieces. No extra instances, input changes, new sounds or server changes.

## Studio replay r31

Dambuilder in Birch Backwater, seed 983452669. Local muted desktop Studio. Starter Pocket Heater, Heat 10, no followers or boosts. The first run paused at 42.543% of the star and the second at 42.280%. These are separate real-time strokes.

- [Paused star](r31-star-stop-small.jpg) and [re-entry](r31-return-small.jpg) kept the same progress in the second run. All 100 wedges remained attached.
- [Arc](r31-arc-live-small.jpg) and [zigzag](r31-zigzag-live-small.jpg) on the next layer kept their backing. After the star, 808 arc and 505 zigzag probes landed on ice. After the arc, 505 of 505 open probes still passed with both quality settings.
- [Released pet](r31-final-pet-small.jpg). No pieces remained after exit. Local real-time video at C:/Noctivane/Sandbox/thaw-a-pet/qa184/spark/r31-process.mp4, 29.45 seconds without audio.

[Checks](r31-checks.json) cover 96 Studio cases with zero failures, including five Breakout cases run directly in TestRunner. The local glaze simulation passed 1,000 sweeps of 32 strips, both orientations, four faces, corner alignment, rollback, expiry and quiet mode. The offline thaw suite passed 40, with two Play cases skipped. No physical phone or multiplayer test in this visual pass.

## Final corner check r32

[Before and after](r32-compare.jpg) and [normal view](r32-star-stop-small.jpg). Build 3dec68c1 keeps the rounded joint on an active white bend through the last 40% of heating. At 42.246% of the star the outer rim now wraps the lower left bend. [Detail at four times scale](r32-tip.jpg) shows a small pixel step on the white core. The final run checked the first layer only, with all 1,010 probes backed by ice and all 100 wedges still connected. The full recording above predates this last corner adjustment.

[Server smoke tests](r32-checks.json) passed 8 PetMetaEngine, 33 Flight, 7 CatchLag and 5 Encounter. The Flight source inspection skipped in Play and passed in Lune. The two new skill checks cover follower priority after Store, net reach, ring drain and the stronger Hearth modifier without a Heat increase. This does not cover multiplayer aura distance, live chase timing or a physical phone.

## Full replay after the corner change and geometry optimisation | r35

Muted Studio, Pocket Heater at Heat 10. [Start](r35-support-start.json) had 100 connected wedges and 1,010 covered probes. [After the star](r35-star-closed2-small.jpg), both [open lines](r35-support-star-closed2.json) had backing at all 808 and 505 probes. [After the arc](r35-arc-done-small.jpg), the [last line](r35-support-arc-done.json) had ice at all 505 probes. Removed portions of the closed arc no longer count. The 20 core wedges stayed connected until [release](r35-final-cleanup-small.jpg). No active lines, focus or shell remained after release. ThawRegions and ThawStroke passed 9 of 9 in Play.

Run `lune run tools/sim/thaw_plans.luau` to compare ordered assignments of ice wedges to lines against 1fac8cb7 over 12 seeds, two quality settings and four layouts. All 96 plans matched. Reusing the three edge normals per wedge and reading segment coordinates directly reduced local planning time. These figures measure the solver in Lune on one host, without rendering.

| Layout | Before median / p90 (ms) | After median / p90 (ms) |
| --- | --- | --- |
| Birch | 5.67 / 13.44 | 0.78 / 1.69 |
| Coral with shell | 8.11 / 20.99 | 1.49 / 2.62 |
| Polar | 12.97 / 26.58 | 1.73 / 3.31 |
| Sanctum | 32.10 / 61.02 | 5.38 / 9.53 |
