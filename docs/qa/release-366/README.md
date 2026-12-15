# R366 · Late-zone catch rates and interrupted Birch thaw

2026-12-13. Isolated silent solo Studio with the serving Rojo after bea4f4ef. [Raw samples, checksums and logs](results.json). **143 tests passed, 0 failed, 0 skipped.** QA runTests covered Catch 60, CatchLag 8, CatchEngine 13, CatchCardHud 4, BestiaryCatchRules 6, Beam 26, Guide 16 and SideCracks 10.

## Runner results

Eight live moving chases earned eight pets in the mock. All times in seconds. Each hold exceeded its prediction by less than the duration of the terminal server tick.

| Zone | Common | Boots / Net | Multiplier | Predicted hold | Observed hold | Release to grant |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| forge | cinder chick | 31 / 20 | 1.0 | 3.081 | 3.141 | 3.522 |
| forge | cinder chick | 31 / 20 | 2.4 | 1.908 | 1.952 | 2.332 |
| grotto | spore snail | 32 / 20 | 1.0 | 5.887 | 5.933 | 6.314 |
| grotto | spore snail | 32 / 20 | 2.4 | 2.537 | 2.603 | 2.984 |
| polar | snow penguin | 41 / 26 | 1.0 | 4.893 | 4.983 | 5.364 |
| polar | snow penguin | 41 / 26 | 2.4 | 2.272 | 2.284 | 2.665 |
| sanctum | shrine sparrow | 47 / 30 | 1.0 | 6.273 | 6.386 | 6.767 |
| sanctum | shrine sparrow | 47 / 30 | 2.4 | 2.658 | 2.769 | 3.150 |

Use QA setZone, setUpgrade for boots and net, teleport to biome origin + (45,4,128), then catchNear to start the real runner without the thaw. Follow the drawn model with Humanoid MoveTo each frame beginning after 40 ms. No jump requests. No network changes. The controls are assisted desktop inputs.

The first four runs were unmodified. For the other four, the temporary solo mock supplied the capped pet catch modifier of 1.6 and a 1.5 event modifier through transient providers. Nothing was written to a live event store. The standard Bonuses.modifiers and LiveOps.modifiers providers were restored before freshJoin and CatchEngine. I checked both results against the original providers and confirmed an overall ring multiplier of 1 before and after.

Predicted hold is the reciprocal of CatchLogic.fillRate for the actual archetype, equipment and multiplier. The server observer sampled elapsed time, in-range delta, ring, ring delta, rate and hidden-runner flag on changes. All 263 positive unclipped increments across 271 changes matched prediction within 6e-16/s. The last tick clamps the ring to 1. Elapsed time runs from observing the newly started chase to its disappearance with a grant. In-range time includes the full last tick.

The four species have different resistance. Spore Snail is heavy and took longer than Snow Penguin. Holding archetype constant, the controller's Common runner predictions are 3.081, 4.562, 4.893, 5.892 s in zone order without boosts and 1.908, 2.196, 2.272, 2.539 s stacked. Those same-archetype numbers are calculation checks.

## Birch checks

| Case | Focus | Actual input | Recovery |
| --- | --- | --- | --- |
| Small Sproutling, Heat 10 | [Two seams](r366startD.jpg) | Followed the projected hand with a scoped mouse click and hold. Repeated the hold at 1302,794 after 2.95% progress. | [Gap cue](r366afterD.jpg) after the first hold. The monitored repeat advanced to 5.90% and returned the cue at 1281,777 after 1.265 s. |
| Medium Birch Fawn, Heat 30 | [Two seams](r366medium.jpg) | BeamQA enter and scoped mouse hold at 787,499 from zero. | [Gap cue](r366mediumgap.jpg) at 803,491 after 1.266 s with 2.68% work. |

For each check I teleported to the first valid computed stand in Birch. All 61 front seam parts projected in the viewport and were nontransparent on both specimens. These counts do not cover off-axis side-crack readability. The cue disappeared by the next frame after the repeat hold, or the first melt for fresh Medium, and stayed hidden through the rest of the hold.

## Warnings and teardown

The first disposable observation script reported `Players.Player.PlayerScripts.Hold366D:14: Incomplete statement: expected assignment or a function call`. I fixed the harness lookup and repeated the Small hold. The original click and screenshots are valid, only the repeat supplies timing. No game script errors. CatchEngine exercised intentional exhausted re-freeze searches. The logs also include the local ConfigService failures, asset 203785492 type mismatch and assistant camera restoration. No game sound sources were present.

Stopped scratch in Edit. The other Studio was independently in Play at the final inventory and was never targeted. 691/691 managed sources and editor buffers matched at startup. HubLayout, HubGround.spec and SpotlightController changed during the session. All 691 matched refreshed Rojo at teardown. No published state, purchases, saves, real profiles or settings changes.
