# HTR-01 offline geometry regression

13 December 2026 · isolated QA worktree at `4351335b` · harness fix `2e167d44`

**All six offline Heaters checks passed.** The two equip and weld checks require a Play session. [R358](release-358/README.md) records eight passes in Studio. No Studio session ran in this review. The gameplay, art and Heaters tests are unchanged.

## Reproduction

Run `lune run tools/sim/run_specs.luau --dom Heaters.spec` from the repository root.

| Revision or change | Actual result |
| --- | --- |
| Baseline | 4 passed, 2 failed, 2 skipped. Heaters.spec line 115 reported `expected 1, got 0` and line 356 reported `attempt to index nil with 'Raycast'`. |
| Three light subclasses and the global workspace alias | 5 passed, 1 failed, 2 skipped. The first reported obstruction was `magma: Fin2 hides the fingers at -0.17, 0.22, -0.4`. |
| Circular cylinder intersection | The next failure was `plasma: Body hides the fingers at -0.17, 0.05, -0.4`. This part is a sphere. |
| Cylinder and sphere intersections | 6 passed, 0 failed, 2 Play-only skips. The original visibility test cleared every tier. |

The old offline raycast treated all parts as oriented boxes. For Fin2 the ray's minimum distance from the cylinder axis over the finite axial interval was 0.517295 studs. Its radius was 0.390000. A box corner produced a false hit. The harness now checks flat end caps and the curved surface for circular cylinders, plus the surface of a sphere. It keeps oriented boxes for other shapes, including nonuniform round parts. Terrain, rendering and physics remain outside this simulator.

## Independent controls

| Command | Result |
| --- | --- |
| `lune run tools/sim/world_env.test.luau` | Passed the workspace identity and light inheritance checks and 26 analytic raycasts. Checked hit positions, distances, normals, cap and side entries, misses inside box corners, finite segments, starting inside and block behavior under identity and transformed frames. |
| `node tools/rbx-check.mjs tools/sim/world_env.luau tools/sim/world_env.test.luau` | Security scan, formatting, lint, types, compile and Rojo build passed. Zero errors and zero warnings. |
| `lune run tools/sim/run_specs.luau --dom World.spec PlacementLint.spec` | 73 passed, zero failed or skipped. Includes both ConnectLint checks and the full offline world build. |

A separate in-memory Lune probe compared 20,000 segments to a distance-minimization check. The 4 × 2 × 2 cylinder had 2,188 hits in 10,000 trials and the diameter-2 sphere had 1,013 hits in the next 10,000. Both had zero hit or miss disagreements and maximum segment fraction error below 1e-11. The probe started at seed 1357, advanced `s = s * 16807 % 2147483647` for each coordinate, and used `8 * s / 2147483647 - 4` for the start and end vectors. It clipped the cylinder interval to its axial slab, minimized squared radial distance on the segment and bisected the first crossing 40 times. It excluded starts inside each solid. This independent numerical comparison used ideal primitives.
