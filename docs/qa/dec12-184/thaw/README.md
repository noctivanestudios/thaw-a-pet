# Frost and release | 12 December 2026

[Next revision with peeling ice, stable widths, finish tolerances, chase timing and menu checks](rev192.md)

## Birch Backwater | Small Dambuilder

Desktop solo Play with scripted input through BeamQA. The baseline at `4f4c948a` and the revision at `00c7ed3a` use the same face, seed and camera setup. The isolated QA place starts muted. Project audio and system volume stay unchanged.

| Step | Frame | Observation |
| --- | --- | --- |
| Previous cut | [Before](r13-before-partial.jpg) | 18 of 32 bright cores remain. Local and server progress agree at 0.20829. |
| Heating | [Contact](r15-active.jpg) | The narrow path follows the beam. The bright uncut line stays visible beyond the warm tip. |
| After lifting | [Groove](r15-settled.jpg) | 18 of 32 bright cores remain. The blue bank has a fine light edge. Local and server progress agree at 0.21216. Frame times vary, so these frames do not measure thaw speed. |
| Next layer | [Peeling edge](r15-split-held2.jpg) | QA copied the live parts at 100 ms and restored the camera to hold the view. Two light facets lift at the left edge. The next two lines remain readable. Eight transient parts in Play, zero by the 249 ms sample. |
| Final release | [133 ms](r15-fan-held2.jpg) and [250 ms](r15-fan-held4.jpg) | A thin piece leads, with the rest moving away from the middle in two groups. The 12 original wedges fade out. The sound holder has its own cleanup timer. |

QA held copies of the game-created wedges in their recorded positions for both release frames. The background, released pet and HUD kept moving. Use the [recorded frame counts](timing.json) for timing. The teardown sample lists a scripted camera because of this diagnostic hold. A separate nine-step quick sweep gained partial credit with 0/31 samples complete and showed no finished cut.

## Checks

- `node tools/rbx-check.mjs` passed format, lint, types, compilation of 583 files and Rojo build. Zero errors or warnings.
- `lune run tools/sim/thaw_glaze.luau` passed 1,000 sweeps across 32 simulated strips on four faces. The client renderer writes into stand-ins here. This checks reversal, rollback, the active cap, quiet mode and expiry. It cannot measure frame rate or enjoyment.
- `lune run tools/sim/run_specs.luau --dom ThawStroke.spec ThawFeel.spec Breakout.spec Thaw.spec SideCracks.spec TracePath.spec Beam.spec CoThaw.spec ThawRejects.spec CoThawEngine.spec` returned 101 passed, 0 failed and 4 Play-only skips. Two require solo Play and two require multiple clients.
- Studio solo on `00c7ed3a` passed Thaw 18/18, ThawRejects 2/2 and ThawStroke 5/5, including the two solo-only checks. These suites overlap with the offline run.
- An independent review identified three cases. Resizing the same layer now preserves closure history. Cutting during the entry animation cannot briefly turn a closed sample back on. Unmarked and remote cracks respect the motion settings. The reviewer rechecked the changes in `00c7ed3a`.

## Phone emulation

The Studio iPhone 7 viewport reported 666 x 374. [Resize during play](r15-phone-resized.jpg) kept the first layer and 18 active cores. Progress remained at 0.21207 when [leaving and re-entering](r15-phone-reentry.jpg). The camera reframed the surface. The [held layer transition](r15-phone-split-held2.jpg) shows the small white lip and both following paths. The [held release](r15-phone-fan-held2.jpg) shows the two banks of wedges in the narrow frame. This used scripted input. Real touch feel, low-end hardware performance and multi-client play remain unverified.

A second re-entry held progress at 0.21107. The existing 0.4 s reveal initially showed 32 of 32 cores. The settled count matched the previous 18 at 717 ms and 1,450 ms. No persistent effect remained. The console contained pre-existing asset 203785492 load messages, Studio TexturePack HTTP 429 responses and mock ConfigService warnings. No thaw runtime errors were observed. The scratch session reported zero playing sounds, restored the default device and stopped Play.
