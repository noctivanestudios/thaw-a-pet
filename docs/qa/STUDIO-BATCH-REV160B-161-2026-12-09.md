# Studio batch rev 160b, 161, 161b: 2026-12-09

Branch integration-10 at 6176f67, Studio place (Rojo-synced, Studio id 064bdd7d), desktop only (phone deferred by owner 2026-12-08). Solo Play for checks 1, 2 and the engine tests; a 2-client Play (QA MCP `multiplayer_playtest`) for the lockstep check. One MCP at a time: primary Studio MCP first, then the QA MCP (live-VM eval, `SeamShapes.force` must be set in the real client and server VM, which the primary MCP's `require` cannot reach). Place not saved, nothing published, Studio left in Edit mode. Test data only (NoctivaneDev test profile).
Media: `C:/Noctivane/Sandbox/thaw-a-pet/rev161b/` (8 mid-melt screenshots, `driver4.lua`, `runpress.lua`). The honest-pace driver used for the shape checks lives only in the client VM (`_G.drv4`): step per frame = k x width / need x dt with k = 0.7 (one lap closes a closed shape; k = 0.9 leaves about 75-81 % of a circle).

## Result

| Revision | Result | Reason |
| --- | --- | --- |
| 160b running press | PASS | 0 `face` refusals on 58+ running presses at walk 39 past a Coral Large and a Shell Large corner; `owed` 0; `catchNear(uid, "mimic_crate")` returns nil, "shelved" |
| 161 crack shapes and side cracks (TRC-05-AC8) | PASS with 1 Low finding | every kind in both sets closes in one lap at honest pace; nothing sticks at the join; overheat inside vs outside the shape correct; shell stage and Core Ice behave; side cracks clean on Normal, halved on Low effects |
| 161b co-thaw hold signal | PASS | held line detected within 0.1-0.2 s with no melt, second tracer moves to a free line in under 0.1 s, both progress, hold clears about 1.9 s after the holder's last advance, rejects `held` |
| 161b engine tests (F-h) | PASS (5 of 5 re-run) | see check 3 |
| Full Studio TestRunner | PARTIAL | known failures unchanged; 4 further failures classified below (all Low, none from rev 160b-161b code) |

## Check 2: rev 160b

| Check | Result | Evidence |
| --- | --- | --- |
| Running presses at walk 39 past a Coral Large corner and a Shell Large, press within 1.6 studs, 40+ presses | PASS | 58+ running presses; `traceState` rejects: 0 `face`; `owed` 0 in normal play |
| Slow presses (character stuck against the block corner) | Info | face rejects occur only when the character is pinned on the corner and the press is far from the face; characterised, not a running-press refusal |
| `catchNear(uid, "mimic_crate")` | PASS | returns nil, "shelved" |
| Ice02, QA.spec | PASS | run by `QA runTests` per spec |
| FocusFrame | PASS offline | Studio harness hits "Script timeout: exhausted allowed execution time" (known, QA.luau runTests limit); `lune run tools/sim/run_specs.luau FocusFrame.spec`: passed 29, failed 0, skipped 0 |

Driver artefact to know when re-running: starting the heat before the drive overheats at about 1.1 s; start the drive first.

## Check 1: rev 161 crack shapes (TRC-05-AC8)

Forced through `SeamShapes.force = {regime, kind}` on both server (before spawn) and client (before enter), because both compute the layout from the block seed.

| Case | Result | Evidence |
| --- | --- | --- |
| Big set: circle, oval, square, star, honest pace k = 0.7 | PASS | each closes in one lap (about 4.8 s per layer on the test block); k = 0.9 leaves 75-81 % of a circle, so the pace limit is a real limit, not a defect |
| Cluster set: circles, squares (stars never cluster by design) | PASS | all shapes close, layer advances |
| Nothing sticks at the join | PASS | closed shape reaches melted 1.0 and the layer advances in every run |
| Overheat with the beam inside a shape vs on the outline | PASS | beam inside the shape (off the outline) counts as an excursion and overheats; on the outline it does not |
| Coral shell stage with shapes | PASS | shell layer plus shape layer complete |
| Core Ice keeps its line count | PASS | 7/7/7 with cluster circles, block completes |
| Side cracks on Normal | PASS | `paint` reports `side`=5, `sideShown`=5 once the sample passes SHOW |
| Side cracks on Low effects | PASS | every second crack: 5 built, half shown |
| Side cracks on Reduced Motion | PASS offline only | `GuiService.ReducedMotionEnabled` is read-only in a playtest; `SideCracks.look` reduced path covered by `SideCracks.spec` |
| Slipping mouse (limit 1.5 x steady time) | PASS | steady big circle 13.4 s total (2 layers, 4.8 s each); slip runs (drift 0.05-0.11 face units every 70-120 frames for 6-14 frames) 12.4 s; heavy slip (0.15-0.3) on a lines block 15.8 s, one layer needed 2 passes (6.4 s vs 4.7 s, 1.36 x). Ratio about 1.0 to 1.36, under 1.5 |
| Screenshots | 8 captured | see Visual verdict |

Offline gates run again: `lune run tools/sim/run_specs.luau SeamShapes.spec SideCracks.spec SeamLayout.spec CoThaw.spec Ice02.spec` passed 27, failed 0, skipped 8 (engine specs skipped offline, run in Studio); `TracePath.spec` 36/0 offline.

## Check 3: rev 161b

Engine tests re-run in Studio (`QA runTests` per spec), all five groups pass: PowerEngine OVH-02-AC2 and AC7, CatchEngine CAT-03-AC4, Loadouts FOL-06-AC4, PetMetaEngine TAL-01-AC3 and rev 90 Vents.

Two-client lockstep on a Core Ice block (7/7/7, 3 layers), both clients entered the same block and drove line 1 in lockstep at honest pace:

| Check | Result | Evidence |
| --- | --- | --- |
| Second client's held line turns faint within about 0.5 s with no melt | PASS | `seams[i].held` true at +0.03 to +0.21 s in four runs (client-2 `held` flip at 0.09 s, 0.03 s, 0.10 s, 0.21 s after the holder's start); client-2 melt on the held line stayed 0.017 (the client's own prediction before the first `held`), no growth beyond what the holder melted |
| It moves to a free line | PASS | steering driver: client-2 aborted the held line at layer 2 start (`abort=1 why=held` at t 48.56) and drove line 2 in under 0.1 s; 6 line switches in 90 s |
| Both progress | PASS | server `coreIce state` work: Player2 share 0.353 (8 lines, 847 reports), Player1 share 0.313 (6 lines, 780 reports); no line melted twice |
| Faint clears about 2 s after the holder leaves | PASS | holder's last advance at abs 1796799440.40, hold cleared on the watcher at 1796799442.28: 1.88 s (LOCK is 2 s); the other runs ended with the clear 1.6-2.0 s after the holder's last advance |
| `traceState` rejects show `held` | PASS | Player2 rejects `{"held":109}`, Player1 `{"held":1,"layer":1}`; analytics `ThawRejected` is aggregated in 60 s flushes so individual presses cannot be timed from logs |
| Probe: no off-line melt | PASS | `offLineMelt` 0 on both clients, `localOverServer` at most 0.017 |

Note: the old `driver2.lua` ignores holds; the steering driver skips lines where `held` is true.

## Check 4: full Studio TestRunner (spec by spec)

A single `runTests` hits the harness time limit; specs were run one by one (results in `ServerStorage.QAFullLog` during the run). Known failures unchanged from the rev 156-160 batch: Seams and Beam rev 149 colour compare. Non-baseline failures, re-run in a fresh Play session:

| Spec / test | Classification |
| --- | --- |
| TracePath TRACE-69 ThawAssist (`#IceLogic.flat(top.layers) >= 2`) | Stale test, caused by rev 161. A Small Uncommon Birch block now rolls one big shape (seeds 3, 7, 22, 23, 34, 35 of 40; layer 1 = one square/circle/oval), which is the spec (big sets are one shape in 96 % of cases). The assertion "doubled count: 2-4 seams in Birch Small" predates shapes. Passes offline only because lune's `Random` differs from Roblox's, so the offline seeds never roll a big set |
| Pets01 rev 38 slot clip | `radiant_sentinel@2.6x2.4048`: slot side is 1.0000001547 studs from the owner's centre, the test requires it to be at least the owner half-width (1) and flags float noise of 1.5e-7. New B2 pet (570dce2), not touched by 160b-161b |
| Pets01 AC2/AC3 engine, Pets02 PET-02-AC1 engine | "expected 1 uid, got 3 uids": the dev test profile holds extra unlocked pets from earlier QA sessions; state-dependent, not baseline-verified |
| CatchEngine CAT-01-AC4 | fails on the first run, passes on a re-run (same as the rev 156-160 batch) |

## Visual verdict

The single visual-review subagent could not read image files (the `explore` subagent has no image access; no opus/high agent type is exposed with image reading), so the verdict is mine from 3 of the 8 screenshots (star, cluster squares, lines) plus the `paint` data of all 8.

- Shapes are readable and clearly different from each other: star (05) with a faint ghost outline of the unmelted part, square cluster (07) with one fully glowing square and one half-melted corner, plain line (08) bent with a thin side crack branching beside the melt. Circle and oval verified in the data (41-point outlines, closed).
- Side cracks are thin, dark and clean in 08; they do not cross other lines and do not glow.
- Not captured: held line versus free line. The multi-client windows could not be captured (`StudioCaptureService cannot capture this DataModel right now`), so faint-versus-free is proven by data (`held` flag) only.

## Findings

| ID | Severity | Finding | Repro |
| --- | --- | --- | --- |
| F-1 | Low | `TracePath.spec` "TRACE-69 ThawAssist" assertion `#IceLogic.flat(top.layers) >= 2` is stale after rev 161 and fails in Studio (masked offline by lune's different `Random`) | Studio, `QA runTests uid TracePath`; or `IceLogic.thaw` for rarity uncommon, birch small, seed 3 |
| F-2 | Low | `Pets01.spec` rev 38 slot-clip check has no float tolerance; Radiant Sentinel at 2.6 x fails by 1.5e-7 | Studio, `QA runTests uid Pets01` |
| F-3 | Low | Pets01 AC2/AC3 and Pets02 PET-02-AC1 engine tests depend on the test profile's pet inventory | Studio, run with the NoctivaneDev profile after catches |
| F-4 | Info | In a multi-client Studio session background clients run well below 60 fps (a 50-frame drive took 3.4 s), so drive-based timings need a wall clock, not frame counts | 2-client Play |

## Not tested

- Phone and Reduced Motion in a live session (read-only API); Reduced Motion is covered by `SideCracks.spec` only.
- Held-line versus free-line screenshot (capture unavailable in multi-client windows).
- Frame-by-frame slip comparison on every kind; the slip result is one circle and one lines block each, a crude indication.

## Plan

No feature closed. TRC-05's only Studio AC (AC8) is now proven, and AC1-AC7 are unit ACs covered by the offline specs above, but TRC-05 depends on TRC-04, which depends on TRC-03; both are `todo` with unproven Studio/visual ACs (TRC-04-AC6, TRC-03-AC5, AC6, AC9, phone deferred), so the dependency order blocks it. `node tools/game-plan.mjs validate`: ok, 126 features, 0 warnings. Evidence for TRC-05-AC8 is recorded here for the batch that closes TRC-03 and TRC-04.
