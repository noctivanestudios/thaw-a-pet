# R361 · Catch movement and starter pointer

The existing silent scratch ran solo in 0/0 dev Mock. The owner session was independently in Play at both inventories and was never targeted. At startup 690/690 managed scripts and editor buffers matched serving Rojo. At teardown 688 matched the original set. Hub and SpotlightController changed externally during the session. The current 690/690 matched on refresh, with zero draft differences. Catch, Movement and QA checksums stayed fixed. No account, live data, admin commands, extra windows or saves.

**Result.** The corrected QA suite passed 5/5 including target refusal, duplicate participant and nested-run refusal. Catch passed 59/59 and Movement 6/6 via the server QA runTests hook, zero skips. [Measurements and console](results.json) include the actual source checksums. [Per-trial data](samples.jsonl) preserve sampled phase transitions and missed range observations.

## Starter check

After pathfinding to the trail target, the scoped virtual pointer clicked [781,548 on ice](r361aim.jpg). [Trace at 1262,463](r361trace.jpg) was confirmed and synced at 0. A virtual mouse hold at that exact point requested 420 ms, raised progress to 3.094% and retired the hand. Exited focus before enabling the controlled catch fixtures.

## CAT-03 status

| Gate | Observation | Remaining limit |
| --- | --- | --- |
| AC3 | Five Common zone 1–2 representatives each on desktop and iPhone 7 preset. All ten MoveTo runs granted. Median held / target was 1.019 on desktop and 1.017 on phone. Five of seven virtual W attempts granted, all five combinations after retries. Median of the five successful keyboard ratios was 1.404. | Assisted play only. A still cannot establish smooth motion. Several shots partly hide the prize behind the avatar, notably [Cinder Chick](r361PForge.jpg) and [Moss Bun](r361PMoss.jpg). No physical phone verdict. |
| AC7 | Recorded burst, dig, cut, vault and rush. No running state sampled below 0.05 studs/s in 28 runs. No recorded suspicion score above 0. | No full one-second distance matrix or complete all-trick performance verdict. |
| AC8 | 390 distinct authoritative trail stamps after >0.2 s within 80% of radius horizontally, excluding breakout. The five with InRange false were above the height limit. A separate 3D dwell monitor found 0 false negatives in 220 qualifying stamps across its enabled subset, including zone 8. | 105/7002 client horizontal samples showed InRange false. The rendered position, local avatar and latest replicated flag are asynchronous. Some cases are explained below. The displayed-pet condition remains open, as do injected jitter, all sizes and all archetypes. No assertion that an individual Movement.check never failed. |

## Reproduction

Invoke QA setZone, setUpgrade for boots and net, then teleport to biome origin + (45,4,70) in Birch or (45,4,128) elsewhere facing −Z. Expected net = biome rules gear, boots = rounded gear × 1.6. Use QA catchNear on the species in the table. This supplies a real moving chase and fixed normal prize, bypassing the ice work. The server selects a valid nearby release. Times are server observations until the run disappeared or the 34 s observation cap. In-range time is cumulative, so interrupted approaches, drain and a dig can make it longer than the reciprocal of the nominal fill rate. Grant is the mock freed counter change. Test earnings and gear are fixtures.

* D = desktop 1967×1124, P = Studio iPhone 7 666×374. Humanoid MoveTo followed the drawn PrizeId model from 0.04 s, requesting a jump when grounded every 1.12 s except Moss Bun and PGround. Local camera followed the run. RenderStepped averaged 59.95–60.05 Hz per trial. This measures callbacks only.
* K = desktop virtual W, camera steered toward the rendered model. Up to seven 2 s key-down intervals separated by capture and polling. No MoveTo or jumps during these attempts. The two timed-out attempts expired with no observed grant at the cap. Their keyboard input ended well before observation did, and QA stopped the pending run before the next trial. Longer uninterrupted W intervals (Hold, 6.5/8.6 s, up to two intervals) caught both. W frames matched moving frames. This demonstrates an input-cadence sensitivity, with no confirmed server under-credit.
* The horizontal columns show qualifying samples / false flags. Server uses each new trail timestamp and Movement.lastValid position. Floor uses the same dwell threshold but accounts for CatchLogic.standing and inRange. The observer repeated the sight-ray exclusions, used the validated root and ignored a floor beyond the allowed 3+8 studs. A dash means that monitor had not yet been added. The rendered column measures horizontal closeness at RenderStepped and includes draws during dig, using the replicated part if the model was not yet loaded. It is a diagnostic upper bound, not a verified visible miss count.

| Trial | Species | Boots / Net | Grant | Run s | Held s | Target s | Server | Floor | Rendered | W frames |
| --- | --- | --- | ---: | ---: | ---: | ---: | --- | --- | --- | ---: |
| DFawn | birch_fawn | 0/0 | 1 | 3.63 | 3.036 | 3.000 | 7/0 | – | 116/0 | – |
| DMoss | moss_bun | 0/0 | 1 | 3.43 | 3.051 | 3.000 | 17/0 | – | 159/0 | – |
| DMole | dusty_mole | 5/3 | 1 | 6.67 | 6.184 | 4.597 | 25/0 | – | 356/6 | – |
| DMeerkat | lookout_meerkat | 5/3 | 1 | 5.85 | 4.683 | 4.597 | 18/0 | – | 252/13 | – |
| DGrub | wiggle_grub | 5/3 | 1 | 5.77 | 5.034 | 4.924 | 10/0 | – | 170/0 | – |
| DForge | cinder_chick | 32/20 | 1 | 3.47 | 3.086 | 3.066 | 5/0 | – | 162/0 | – |
| DSlow | cinder_chick | 20/20 | 1 | 3.90 | 3.518 | 3.457 | 17/0 | – | 192/0 | – |
| DEmber | ember_salamander | 32/20 | 1 | 3.45 | 3.067 | 3.066 | 15/0 | – | 163/0 | – |
| DExpected | ember_salamander | 19/12 | 1 | 9.30 | 8.918 | 8.893 | 11/0 | – | 512/0 | – |
| PFawn | birch_fawn | 0/0 | 1 | 3.48 | 3.050 | 3.000 | 7/0 | – | 120/0 | – |
| PMoss | moss_bun | 0/0 | 1 | 3.40 | 3.018 | 3.000 | 15/0 | – | 158/0 | – |
| PMole | dusty_mole | 5/3 | 1 | 6.77 | 6.169 | 4.597 | 20/2 | – | 359/13 | – |
| PMeerkat | lookout_meerkat | 5/3 | 1 | 5.96 | 4.695 | 4.597 | 10/2 | 8/0 | 280/41 | – |
| PGrub | wiggle_grub | 5/3 | 1 | 5.73 | 4.998 | 4.924 | 9/0 | 9/0 | 172/7 | – |
| PForge | cinder_chick | 32/20 | 1 | 3.56 | 3.080 | 3.066 | 9/1 | 8/0 | 169/7 | – |
| PSlow | cinder_chick | 20/20 | 1 | 3.85 | 3.464 | 3.457 | 20/0 | 20/0 | 187/0 | – |
| PEmber | ember_salamander | 32/20 | 1 | 3.47 | 3.093 | 3.066 | 15/0 | 15/0 | 165/0 | – |
| PExpected | ember_salamander | 19/12 | 1 | 10.05 | 8.982 | 8.893 | 11/0 | 11/0 | 496/0 | – |
| PGround | dusty_mole | 5/3 | 1 | 6.51 | 6.131 | 4.597 | 27/0 | 27/0 | 346/0 | – |
| PRepeat | dusty_mole | 5/3 | 1 | 6.64 | 6.146 | 4.597 | 23/0 | 23/0 | 353/6 | – |
| PZone8 | shrine_sparrow | 34/21 | 1 | 15.73 | 14.214 | 14.098 | 41/0 | 41/0 | 623/8 | – |
| KFawn | birch_fawn | 0/0 | 1 | 4.61 | 3.084 | 3.000 | 6/0 | 6/0 | 69/2 | 149 |
| KMoss | moss_bun | 0/0 | 0 | 34.01 | 2.417 | 3.000 | 0/0 | 0/0 | 107/0 | 842 |
| KMole | dusty_mole | 5/3 | 1 | 14.89 | 8.247 | 4.597 | 10/0 | 10/0 | 307/1 | 604 |
| KMeerkat | lookout_meerkat | 5/3 | 0 | 34.01 | 3.577 | 4.597 | 5/0 | 5/0 | 156/0 | 841 |
| KGrub | wiggle_grub | 5/3 | 1 | 15.46 | 6.914 | 4.924 | 14/0 | 14/0 | 277/1 | 601 |
| HoldMoss | moss_bun | 0/0 | 1 | 3.61 | 3.016 | 3.000 | 4/0 | 4/0 | 170/0 | 202 |
| HoldMeerkat | lookout_meerkat | 5/3 | 1 | 14.86 | 7.464 | 4.597 | 19/0 | 19/0 | 406/0 | 812 |

## Exceptions and evidence

* [Phone Mole](r361PMole.jpg) had two server misses at horizontal 3.92 and 4.79. Replaying the rays at the recorded positions found Ground.Base at Y 0. Feet were 9.029 and 9.652 above it. [Meerkat](r361PMeerkat.jpg) showed two more with feet 10.058 and 8.234 above ground. The fifth was [Cinder Chick](r361PForge.jpg) at 8.106. All exceed the eight-stud ground reach. PGround repeated Mole without jumps and logged 0/346 horizontal rendered mismatches.
* [Phone Grub](r361PGrub.jpg) at 3.569 s had rendered separation 1.43 and root Y 4.31. The out-of-range server sample 34 ms earlier used a validated root Y 11.033 and separation 6.69 with radius 7.9. It missed the 6.32 horizontal qualifying threshold. [Shrine Sparrow](r361PZone8.jpg) had a rendered gap 6.93 while the latest false server sample had a horizontal gap over 18. These show why an already visible catch-ring pause should not be counted as proof of lost eligible server credit.
* The 10 Hz server observations and rendered samples are correlated by Workspace server time for later runs. The first desktop mismatches did not have that added clock. Local ping was near zero, without induced network jitter. Raw server timeline rows record elapsed milliseconds, state, horizontal separation, speed and ring. Server out-of-range rows record synchronized time, state, validated root, runner position, ring and vanish flag. Trial IDs match the image suffixes where captured, including the [first W attempt](r361KFawn.jpg), [Moss Bun](r361KMoss.jpg), [Mole](r361KMole.jpg), [Meerkat](r361KMeerkat.jpg) and [Grub](r361KGrub.jpg).
* No MessageErrors or game sound sources on either peer. ConfigService unavailable in the local mock for Suspicion, KillSwitch and LiveOps. Both logs reported `ContentId: rbxassetid://203785492 failed due to: Asset type does not match requested type`. The Studio assistant also reported a camera type restoration. The simulator returned to default 1967×1124 and scratch returned to Edit. No game sources changed by this test.
