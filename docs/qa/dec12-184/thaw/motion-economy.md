# Pet identity, movement and catch verification | 2026-12-13

At ae77e1eb the owner Edit session matched all 604 Rojo scripts and 604 editor drafts before and after both Polar tests. All 13 assertions passed on detached copies. No Play session was started.

[Before and after, 40 species](r202/pairs.png) | [Kilncoil in flight](r202/flight-kilncoil.png) | [Visual decisions](rev202.md) | [Ordinary catch curve](rev203.md)

## Motion and skill visibility

The [Studio audit](r203/full-motion-7d58cca2.json) sampled all 156 species at 7d58cca2. Low update rates previously flagged 173 movement cases and one exhibit sink. The highest rate flagged a slide that floated. After adjusting the animation cadence, fin and wing sweeps, landing recovery and resting poses, all three sampled sets had zero flags. This checks the specified pose and contact limits. It cannot detect every artistic flaw.

| Hz | States | Frames | Flags after |
|---:|---:|---:|---:|
| 10 | 2,496 | 76,908 | 0 |
| 30 | 2,496 | 227,604 | 0 |
| 60 | 2,652 | 481,416 | 0 |

Studio PetAnim passed 27/27. The offline PetAnim, PetAnimAudit, Companion, FairyMotion and SleepEyes run passed 42/42. The deliberately misconfigured chained tail is a negative control. It correctly triggered the mirror diagnostic.

At 666 x 374, [12 phone rotations](r203/skill-rotations.json) logged 46,345 frames over 772.19 seconds. Each skill caption was observed for at least 64 seconds after settling. The widest used 225 of 234 px. No captions clipped. The [other seven](r198/s3-rotation-60-Client.json) contributed 6,818 earlier samples. This verifies the visible text. SKL-01 still requires the three-player check. R14 applies Hearth via the reciprocal line-width multiplier. The Fennec measured 0.970874 and the Phoenix 0.892857. Neither raised Heat.

| Howl Wolf targeting Hootlet | Snow | Dark test plane |
|---|---|---|
| 20 studs | [39.5 px](r203/keen-snow-20-side.jpg) | [View](r203/keen-dark-20.jpg) |
| 50 studs | [19.9 px](r203/keen-snow-50-side.jpg) | [View](r203/keen-dark-50.jpg) |
| 90 studs | [19.2 px](r203/keen-snow-90-side.jpg) | [View](r203/keen-dark-90.jpg) |
| 150 studs | [17.1 px](r203/keen-snow-150-angle.jpg) | [View](r203/keen-dark-150.jpg) |

Measurements use viewport coordinates. Saved images are 450 x 253. Pitch stayed at -15 degrees. A [tree](r203/keen-snow-50.jpg) and a [wall](r203/keen-snow-150-side.jpg) obstruct specific views, so the table uses alternative yaw angles. The dark plane was local to the test. [Normal](r203/keen-pulse.json) pulsed, [Low](r203/keen-low.json) held still. In [two](r203/keen-render-order1.json) [trials](r203/keen-render-order2.json) the marker, edge outline and [Hearth ring](r203/skl-hearth-ring.jpg) hid and returned in the first rendered frame after focus changed.

## Repeatable Studio tests

Two passes on one isolated mock ran [Soc02](r203/c6897744-Soc02-2.json) 15/15, [Zones](r203/c6897744-Zones-2.json) 12/12 and [CoreIceEngine](r203/c6897744-CoreIceEngine-2.json) 3/3. [Comparisons](r203/reward-diffs-c6897744.json) found no changes in the monitored server or client fields, including the delayed read. The profile had a follower, title, earned item, nonzero wallet, an active warmth timer and 106/107 album progress. [Near-unlock check](r203/heartwood-7d58cca2-summary.json). Synthetic catches previously left rewards in the test profile. QaRewards restores the scope. The Core test uses the real CoreIce module and redirects the rare reward notification so that the lobby rest is unaffected. The random Legendary path was not forced.

The [connected owner Edit place](r203/owner-8efab8f6.json) matched the serving Rojo source and editor drafts on 604/604 documents. No owner Play or publishing. At ad52d17d the static check compiled 600 files, passed lint, types and Rojo build, and 81 Node tests passed.

## Full catch simulation

The 30-seed check failed. The 1,320 flight-on runs produced 567 flights, zero landing or arc faults, zero stuck, inside or outside observations. The highest repeat count for one span was two. All eleven flight species missed the 10-stud median gain. Kilncoil flew in 42 percent of 120 cover chases with median gain 7.1. Its flight-off comparison missed seed 63007 when three gear steps behind. Keep CAT-05 open. The paired encounter sample in rev202 uses a different obstacle field.

The stun gate also failed. The original Beluga run timed out six times across 360 paired chases. At seed 26012 a chaser with three levels less gear spent 131.8 s within range yet finished with only 64 percent progress. Short breaks on slick ice are costly for long catches. To reproduce individual diagnostics run the commands below. A focused result cannot substitute for the full check.

~~~sh
lune run tools/sim/catch_sim.luau --runs 30 --cover --focus kilncoil
lune run tools/sim/catch_sim.luau --runs 30 --twist stun --focus beluga
~~~

### Tired Polar runners

At ae77e1eb, after 25 seconds, a tired runner checks for dry ground on a turn or as it approaches an ice sheet. A broad sheet with no comparable alternative leaves the held line alone. The check uses cached sheet data with up to six extra samples per decision and no extra world casts. Movement, ring fill, drain, stun duration and the first 25 seconds are unchanged.

| Beluga check | Original, 30 seeds | Revised, 30 seeds | Revised, 60 seeds |
|---|---:|---:|---:|
| Caught across six chasers, stun on and off | 354/360 | 360/360 | 720/720 |
| Phone without dodge, stun on, median | 54.9 s | 47.9 s | 49.1 s |
| Phone with dodge, stun on, median | 63.7 s | 54.8 s | 52.8 s |
| Phone with dodge, stun off, median | 53.5 s | 51.3 s | 49.9 s |

The first 30 seeds overlap. The common Polar control at 100 runs per archetype was 600/600 with median 14.3 s and P90 21.7 s, unchanged. Catch, Flight, Encounter and Slick passed 88/88 including both fresh and held-line tests. The mixed ten-runner offline performance sample measured 0.609 ms per tick. The separate sixteen-runner mirror measured median 1.028 ms, P95 1.395 ms in Lune. These are local simulations.

CAT-06 remains open. The 60-seed runs miss the 80 percent stun target for lead (128/162), behind (58/78) and phone (135/170), and all six chasers miss the looping limit. Sidestepping avoided 174/174 normal and 172/172 phone strikes. No change to hitboxes or warnings.

### Stun steering follow-up

During a tell a pet follows the visible lane. On the first free tick it could resume a line and a turn from before the warning, pulling a straight chaser out of the hit area during latency compensation. At f40f1978 the lane becomes the current line. An owner still ahead can force a turn immediately. Width, reaction time, strike timing and hit tests stay unchanged.

The [eight-species run](r203/stun-steering.md) caught all 2,880 chases across 30 seeds, six controls and both settings. Straight and predictive chasers without an intentional dodge took 2,298 of 2,333 strikes. Chasers stepping aside took 2 of 1,335. Each individual row met its hit target. Glimmeye with lead pursuit went from 68/95 to 88/90. All 34 path checks still failed. Beluga with a dodge exceeded its time ratio in this sample (54.8 vs 48.5 s). The separate 60-seed diagnostic passed time and hit targets with 720 catches but all six path checks still failed. Keep CAT-06 open.

Independent review found that searching for a dry route could cancel a necessary turn for one tick at a broad shoreline. At be1de16d the runner first avoids the owner. A new test reproduced a missing turn before the fix. The 30-seed Beluga check returned the same six rows as above. Catch, Stun, Flight, Slick and Encounter passed 96/96. The local build compiled all 600 files with no warnings.

## First two catches

The [two earlier runs](rev198.md) with scripted walking and beam input measured 29.0 and 28.7 seconds to first capture. The [virtual input runs](rev199.md) took 70.6 and 95.5 seconds. All four timers start at control handoff. Do not pool the two methods. The difference needs a real input check before changing first-block difficulty.

Both 5df86869 Studio fixture reports were byte-identical. This [single copy](r203/guide-delayed.json) matches the current Ftu01.spec SHA-256 and has 11 passing tests. The delayed-card case holds the message while the reveal is queued past 20 seconds and shows it after closing. FTU-01 still needs the desktop and phone route with ordinary inputs, a queued reveal during Play, optional menu tips after the second capture and the sequence of events through Amber. Neither open Edit session was used to start Play.

## Economy simulation

The full 200-seed report passed at ad52d17d with `node tools/sim/economy_sim.mjs --check`. All 10 early progression windows held. Median first pet 30 s, Heat Gun 69 s, first four exhibit slots 117 s, Amber 5.2 min. The stress profile peaked at 5.42e15 against a clamp of 9.01e15. The model activates earned boosts immediately. It compares an aggressive play style with fixed schedules, without estimating new players' actual behaviour.

The report tracks the first Legendary or better, counting unsuccessful runs at the end of the distribution. The last column is conditional on reaching zone 8. Five of the any-zone players never reached it during the simulation.

| Comet strategy | Caught | P50 | P90 | P99 | Zone 8 without one |
|---|---|---|---|---|---|
| Off | 156/200 | 13.77 h | not reached | not reached | 110/200 (55.0 %) |
| Farm zone | 191/200 | 7.10 h | 16.81 h | not reached | 55/200 (27.5 %) |
| Any zone | 200/200 | 103.7 min | 4.26 h | 6.98 h | 0/195 (0.0 %) |

For the following eight-hour comparison each simulated server starts all players together. Everyone on a given server uses the same strategy. They share 30 ordinary blocks per zone and one comet per server. The one-player shared-field runs below use different seeds and a shorter observation window from the solo report above.

| Players | Comet strategy | Servers | Caught Legendary+ in 8 h | First Legendary+ P50 | Claims / player-hour |
|---|---|---|---|---|---|
| 1 | farm | 200 | 114/200 (57.0 %) | 7.51 h | 0.64 |
| 1 | any | 200 | 199/200 (99.5 %) | 101.6 min | 8.77 |
| 8 | farm | 25 | 81/200 (40.5 %) | not reached | 0.20 |
| 8 | any | 25 | 127/200 (63.5 %) | 6.51 h | 1.15 |
| 16 | farm | 13 | 58/208 (27.9 %) | not reached | 0.11 |
| 16 | any | 13 | 93/208 (44.7 %) | not reached | 0.59 |

The model awards the prize to the first eligible arrival at a zone midpoint. It accounts for travel, expiry, launch, impact and delay after cracking. It omits detailed routes, intra-zone distances, mixed strategies and contests during a thaw. Finishing the same walk cannot reserve two copies. Staggered joins and Core Ice participation yield to earlier decisions. Interrupted walks count towards the estimated value of movement skills.

Solo comet hunting is a large supply advantage, particularly when compared with full servers. Measure actual time from landing to crack, distance walked, arrivals per comet, server size and reward rarity before retuning. A solo change would also affect full servers. The simulation changes have no effect on live drop odds, prices or equipment.
