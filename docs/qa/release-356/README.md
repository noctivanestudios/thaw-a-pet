# CAT-03 to CAT-07 • Studio retest

13 December 2026 · d04b56be · [Measurements](results.json) · [Baseline failures](../release-355/README.md)

**All three R355 failures cleared on this build.** Solo Studio on the built world in the existing local 0/0 scratch fixture with fresh schema-v7 dev mock. Server and client both had zero game audio sources. Opening comparison matched all 673 served scripts and buffers. At teardown those 673 still matched and an unrelated TrailGoals module had appeared. A fresh Rojo comparison matched all 674 scripts and buffers, with only the two scratch guards extra. Play stopped and both windows were in Edit. No owner Play, saved place, account action or Studio preference change.

## Engine evidence

Use `game.ServerStorage.QA:Invoke("runTests", player.UserId, "<suite>.spec")` from server Play after the character spawns. Unmodified TestRunner results were 142 passed, zero failures and one Lune-only source scan skipped. CatchEngine 13 and Catch 56 passed again in a second consecutive run.

| Suite | Passed | Skipped |
| --- | ---: | ---: |
| CatchEngine | 13 | 0 |
| Catch | 56 | 0 |
| CatchLag | 8 | 0 |
| Flight | 47 | 1 |
| Stun | 6 | 0 |
| EncounterEngine | 1 | 0 |
| Encounter | 8 | 0 |
| ThawRejects | 3 | 0 |

- **Collision and cost.** Same built Birch zone, Random.new(31), 16 steering states, 10 warm-up and 60 measured ticks. Median/p95/max were 1.026/1.227/1.281 ms and 1.049/1.250/1.305 ms. Neither recorded overlap. Both recorded 7 vaults, 10 zigzags, 8 blinks, 8 bursts and 14 hurdle checks. A third instrumented replay recorded zero colliding end positions. Replaying the exact R355 chords via `Catch.probe()` with the movement argument true stopped at Reeds4.Stalk1 after 1.80482 of 2.19920 studs and Cluster13.Hero.Trunk after 0.20162 of 0.77000. Thin center rays still passed both.
- **Edge and breakout.** Catch's 60-step wall/leash test passed twice. Repeated the updated breakout sample loop separately nine times in transient test code. With the player standing over the actual fresh runner, all nine had positive ring and zero movement, at ages 0.39763 to 0.48224 s before the 0.50 s hold ended.
- **Rejections.** The two controlled bad-argument reports in ThawRejects emitted one `ThawRejected value=2 fields=args,TraceUpdate`. No duplicate was emitted on the second drain.

## Desktop chase handoff

Use QA setZone and setUpgrade with Net = zone gear and Boots = nearest integer to gear × 1.6. QA teleport places the test character relative to each biome origin. Use catchNear for a live runner and drive Humanoid MoveTo toward the rendered model matched by PrizeId each RenderStepped frame. The harness tracked a camera centered between player and runner, so screenshots show an assisted view. No role, paid entitlement or time changes. For the late-zone tests only, the disposable mock caught-count was set from 2 to the eligibility threshold 25. Player speed, runner movement, health, stuns, ring progress and grants were processed by gameplay. No live data.

| Trial | Boots / Net | Server catch time | Client in range | Observed |
| --- | --- | ---: | ---: | --- |
| [Birch Reedling](r356reedling.jpg) | 0 / 0 | 3.383 s | 2.952 s | Burst then running. First catch. |
| [Amber Wiggle Grub](r356grub.jpg) | 5 / 3 | 5.349 s | 4.969 s | Three cut tells and changes of direction. The nearby Reedling in this shot is the follower. |
| [Coral Inky Octopus](r356ink.jpg) · [later frame](r356ink2.jpg) | 10 / 6 | 14.631 s | 12.535 s | Rush, recovery, cuts and stunTell. Humanoid WalkSpeed 26 → 0 → 26 for 0.815 s, health 3 at catch. |
| Forge Kilncoil, first two | 19 / 12 | 22.224 s and 21.948 s | 21.488 s and 21.554 s | Repeated rushTell, rush and rushRest. First trial ended at health 1, down from 3. Neither took flight. |
| [Forge Kilncoil over ice](r356flight.jpg) | 19 / 12 | 49.696 s | split sample | One real flight, then cut and rush sequences. The 30 s capture window ended at ring 0.84 and sampling restarted on the same chase. The server duration includes the gap. |
| Birch Reedling escape | 0 / 0 | no grant | 0 s | Distanced escape, freezing, a refrozen block, unchanged wallet and caught count. |

The opening four positions were biome origin + (45, 4, 128) facing −Z. The second Forge attempt used (10.93, 4, −2336.16) facing −Z but the game moved the release clear of other ice. For the third, use (10.93, 4, −2376.16) facing +Z, moving after 1 s instead of 0.22 s. The server chose one crossing starting near (10.93, 0, −2368.16). Client states flyTell at 0.501, fly at 0.934, land at 2.284 and running at 2.701 s. The bright marker and existing ice partially obscure the pet in this frame. Do not use it to sign off visual clarity.

In-range times integrate the replicated InRange flag. Catch times use server PetCaught. The client sampled 59.93–60.01 RenderStepped frames per second, with no explicit focus change. This does not measure foreground GPU presentation, device performance or a 16-player live server. The tests used scripted movement and represent individual samples.

## CAT-03 acceptance matrix

| AC | Evidence | Remaining |
| --- | --- | --- |
| 1 | Catch 56/56 including open-line selection, edge/leash, no stop-go, speed and floor tests. Built-world drift and pit cases passed. | This run did not replay every zone and obstacle configuration. |
| 2 | Built-world 16-state fixture twice, both below budget, no overlaps. Direct swept regression verified. | Live Catch.tickCost with 16 real active owners. |
| 3 | Desktop samples above show an ordinary Common runner and trickster caught at matched gear. The recorded positions show the second cut changing course from roughly (39, −780) to (21, −769) on X/Z. | Keyboard and phone at player pace, each available Common archetype, jump and blink visibility, median versus target. The stills alone cannot establish smooth motion. |
| 4 | Walked away from (45, 4, −344) on Birch. Client observed freezing +5.650 s, runner gone by +6.203. Block bottom 0.00000024 above Ground.Base, server and client center (41.629, 1.955, −392.741). Replicated countdown read “Your pet  1:04”. Engine re-freeze focus and cleanup passed. | [The test camera was obstructed](r356freeze.jpg). Visually verify countdown, absence of edge arrow, exact transition duration and removal on each terminal route. |
| 5 | Catch suite covered proximity reset, invalid-movement pause and vanish. Natural escape emitted one CatchRefrozen far,common. | No separate timed live sweep of all 3/20/60 s branches. |
| 6 | CatchEngine movement rejection passed. Movement 6/6 on R355, same spec hash. | Dedicated live jitter and stall matrix remains unmeasured. |
| 7 | Catch suite included dash, vanish and speed limits. Traced real burst and cut states. | Every trick over a full gear/distance matrix was not sampled live. |
| 8 | CatchLag 8/8 including 50–350 ms modeled jitter and a full flight. CatchQA reported ~0.30 s rewind in the local chases. | True jitter, jumping and hopping across all sizes and both target zones. No network settings were changed. |
| 9 | Desktop traces showed turns in the first two zones and a straight Forge span. | No all-style loop/orbit simulation in this Studio run or manual verdict for the full matrix. |

CAT-04's vault fixtures passed. CAT-05 has a live crossing and 47 logic cases. CAT-06 has an actual stun and restored control, without a timed visual capture of the strike or the full three-species phone matrix. CAT-07 has real rush and health changes plus scripted checked-position dodges in EncounterEngine. Bystander effects need multiple players. No audio judgment was made.

Diagnostics in the JSON include deliberate re-freeze search retries, unavailable ConfigService reads and the 203785492 asset-type mismatch. One additional inspection tried to read missing block size data from a server table and was corrected by reading actual replicated parts. No gameplay source or scene edits were retained.
