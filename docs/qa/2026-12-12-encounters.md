# Wild encounters and companions, 2026-12-12

Launch scope at spec 177, branch fix/playtest-1212, code through ef8938c. CAT-03 is in progress. CAT-05, CAT-06, CAT-07, FOL-04, FOL-07 and QA-01 still require evidence or dependencies. No publishing or production data changes.

## Player experience

* Wild behavior follows actual normalized species size times rolled scale. Provisional boundaries in studs are 2.9, 4 and 5.3. Normal-size splits are 85 evasive, 31 shoving, 22 tumbling and 16 charging. Heavy and trickster runners differ in reach or timing. At most three rushes, a locked orange strip for 0.9 s and a 1.15 s recovery opening. A large or giant hit costs the chaser one heart. Hearts stay hidden until damage and recovery waits while the runner threatens the player.
* Server checks include movement, feet along the swept strip, protection, zone, obstacles and nearby hazards. Stun and rush share immunity. Bystanders get 60% force and no direct heart loss. Test indirect falls, hazards and griefing with real clients. The solo engine test covers scripted dodges only.
* Companions use shared family poses. Quiet existing cues stand in for dedicated sleep, wake, joy and collision sounds. The audio events fired. Loudness and choice of sounds still need listening tests.

## Studio Play evidence

Astra used one Studio client and mock data, including Galaxy A06 emulation. Raw traces live under C:/Noctivane/Sandbox/thaw-a-pet/qa-178. The runs below include repeated tests and separate builds.

| Scenario | Result |
| --- | --- |
| Star Mammoth | [Warning](encounters/phone-warn.jpg) at 2.420 s, charge at 3.387, 3 to 2 hearts at 3.737, recovery 3.836 to 5.070. A [sidestep](encounters/phone-dodge.jpg) preserved all three. |
| Recovery and death | A heal just before the third hit interrupted the sequence. With danger blocking that heal, hits at 3.972, 11.872 and 20.272 s reached zero and [ragdoll](encounters/lethal-after.jpg). Respawn gave three hearts with the same three pets. This run predates the launch fix. |
| Knockback | Initially only 0.09 stud of displacement. Owning the rig briefly on the server and applying the same velocity change per assembly gave 12.33 studs. Automatic ownership returned, movement resumed and the second hit eight seconds later worked. See launch-client, launch-server, launch-done traces. |
| Inky Octopus | [Stun](encounters/thumb-ink-final.jpg) stopped walking and jumping for 0.800 s, restored speed 22, cost no hearts. Retest strips 0.700 and 0.702 s. Catch count 25 to 26. |
| Birch and giant | Mossbun caught in 6.13 s, inventory 3 to 4. Size 1.6 wild mammoth measured about 9.61 studs and refroze. |
| Barkquill, Mossbun and Birchling Fawn | [Seated](encounters/sleep-seated.jpg) after 10.55, 13.08 and 12.11 s. [Asleep](encounters/sleep-asleep.jpg) at 36.61, 41.38 and 42.38 s. All [awake](encounters/sleep-awake.jpg) within 0.832 s of movement. One sleep, wake and joy cue per pack. Tutorial partly obscured the fawn. |
| Five 2.6 mammoths | Tusk occlusion persisted after a turn even with a clear target slot. Followers now settle to the actual slot. At the matching 170 degree layout after turning, stepping and jumping, [all five visible](encounters/five9-cleared.jpg), [zero overlap](encounters/five9-final.txt). At a side angle one obstructed slot still fades. Remaining checks include base, details, transitions and physical devices. |

[CatchEngine](encounters/engine-retest.json) 13/13 after moving the forced-away fixture outside the ring. A 16-runner benchmark measured 0.939 ms median, 1.263 p95 and 1.468 maximum against a 1.6 ms budget. Catch 40/40. [Engine batch](encounters/engine8.json) includes CatchLag 7, Stun 6, Encounter 4, EncounterEngine 1 and Companion 3 passing. [Final retest](encounters/engine9.json) passed 21 Flight and 6 FollowRest with two offline-only cases skipped. On a clean link fast zigzags had overshot by 1.175 studs. Reduced short-trip high-speed extrapolation and added a deterministic regression.

Play stopped. Edit restored LiveDevData=true and 1967x1124 default viewport. Known 203785492 asset mismatch and absent ConfigService keys killswitch, security_tuning and liveops_paused persisted. No new game error in the last console.

## Offline checks and remaining risk

* Format, lint, types, compilation of 545 files and Rojo build passed. Plan validates with 169 launch entries and unchanged requirements. Targeted Lune runs passed 40 Catch, 36 combined Flight/Stun/Encounter/Hearts and 33 in the lag/follower batch. Run timing tests in isolation. Catch exceeded its 1 ms budget under concurrent load and passed alone. Family pose checks covered 462 clips and 770 poses offline.
* Full baseline command `lune run tools/sim/catch_sim.luau --check` failed at a824ba8. Zone 8 median 16.2 s versus 16.3 in zone 7. Flight frequency 3-47% against at least 50%, Manta 21% with 9.1 studs gained against 10. Six invalid flights and some timeouts. See local ctx-logs/20261212-035017-catch178-1451.log.
* Intermediate `--twist stun` paired matrix had 39 failures including 35 path checks, low Glimmeye hit rates and Beluga phone catch differences. See 20261212-040647-cat06sim178-1740.log. This predates the final reaction timing correction.
* Latest smoke runs `--twist stun --runs 1` and `--twist flight --cover --felt --runs 1` both returned 1 on balance gates. The latter covered nine species by four profiles. One seed per cell cannot establish balance. The final full matrix has not run. Keep the thresholds. Fix repeated loops, verify flight selection on real cover and rerun paired simulations.
* [Flight review](../reviews/2026-12-12-codex-tests-CAT-05.md) and [stun review](../reviews/2026-12-12-codex-tests-CAT-06.md) remain open. Complete the CAT-03 archetype/zone matrix, phone touch, high-latency and multiplayer checks including bystanders, respawn, griefing and physics load.

## Combined encounter check at e4febdb

The simulator and server share EncounterLogic for priority, timing and movement. Run 'lune run tools/sim/catch_sim.luau --encounters star_mammoth,inky_octopus,manta_glider,beluga,moon_maid,cloud_courier,aurora_princess --ping --runs 10'. Paired seeds, simulated 50-350 ms lag. A straight pursuit caught 66/70. Two Mammoth and two Beluga chases ended in death. The dodge profile caught 70/70 with no hits or stuns. Of 30 Mammoth rushes per profile, 21 hit the pursuer. Beluga caused 18 hits and 8 stuns, Inky 19 stuns. Neither profile got stuck. Manta and Moon Maid flew only twice each in ten straight chases, the other fairies never flew. The run also logged 31 loops for Moon Maid. This is a diagnostic sample. Launch displacement uses 0.385 times the impulse to approximate the Studio measurement. Real bystander physics and the full balance gates remain open.

Studio Play at 68ae4ed passed Encounter 5/5 and EncounterEngine 1/1. The first combined v77 tree had only one lower seam in one quadrant. See the separate tree report for the correction.

## CAT-05 | second ridge and carried tell

After e02e55d the reverse probe could still report a second ridge at 34..38 as the far side of a first ridge at 8..12. The new regression first failed with 'missed arc'. 5d39252 bounds that probe by the approach distance, reachable landing length and the body radius. The resulting landing matches the isolated ridge to 0.01 stud within 64 queries.

The same smoke command 'lune run tools/sim/catch_sim.luau --twist flight --cover --felt --runs 1' went from 2 to 4 flights across 36 chases. All four were valid, none stuck or out of bounds. Only Moon Maid met the 50% frequency target, with 2.6 studs median gain. 96% of 1163 decisions reported at least one line without a span. The matrix **failed**. Keep CAT-03 and CAT-05 open. Local log 20261212-044846-farflight178-1546.log. This is one seed per cell.

The first A06 Play hit a stale diagnostic count after a successful takeoff. The carried-tell regression measured zero real ray calls but reported two left over from the preceding tick. Reset the count before any carried stage and in rushStep. Flight, CatchLag and Encounter passed 37/37 offline with both regressions. Type, lint, format, 545 compiled files and Rojo passed.

## CAT-05 | a cooldown expires inside a tick

A second Studio run still failed the readiness check after 6fc206a. The previous test sampled readiness before steer, which subtracts dt before it considers the pull. Setting twistCd to half a tick reproduced the mismatch offline (expected 0, observed 2, pullred179b). Check readiness at each actual pull ray, assert height and ray count, and require coverage of the half-tick case. The carried-stage test remains separate. Lune passed 25/25. Fresh Studio Play passed 24 with one offline source scan skipped, see [HD results](book180/hd-tests.json). These tests do not establish chase balance.

## CAT-05 | precision at the landing limit

A sandbox-only delayed-decision trial produced a flight fault logged as length 28.0. With a take-off starting at x=2.331 plus the tell distance, Flight.spec reproduced an actual 28.000001907348633 studs. The planner now checks the stored endpoint before probing it, nudges a rounded overshoot 0.0005 studs inside the permitted interval (less if narrower), and uses measured distance for peak and air time. The first draft could try a rounded centre repeatedly. Two stalled local simulations were stopped. The final version keeps the decreasing search cursor independent of measured distance.

Offline Flight/CatchLag/Encounter 38/38, type/lint/format, 545 compiles and Rojo passed. Same 36-chase smoke, 4 flights, zero arc or landing faults, zero stuck or outside (050718-floatsim180b). The delayed-decision branch produced 3 flights with no faults (050719-float180trialb) and was discarded. Both runs still fail frequency and gain. No balance threshold changed.

## CAT-03 and CAT-05 | Flight decision scheduling

590cfe9d fixes starvation under contention. With 16 eligible runners in a fixed order at 10 Hz, two decisions per tick and a 0.5 s retry interval, the first ten could take every slot. Two regression cases failed before the change. The server now reserves slots for deferred callers in waiting order. Stale requests expire after a missed tick. The cap remains two. Offline Flight, CatchLag and Encounter passed 43/43. A live 16-runner test is pending.

Separate pre-fix single-chase smoke at 6b342607 used catch_sim.luau --twist flight --cover --felt --runs 5. Ten eligible species including Princess Boris, four profiles and five seeds made 200 chases. There were 6,332 decisions, 95% without a span, 49 flights, 1.12–1.46 seconds airborne, no landing or arc faults, stuck, inside or outside ticks. Ice Wyvern, Aurora Princess and Seraph Owl each flew in 0/20. Frequency and path gain gates failed. This small sample does not replace 200 runs per cell. The scheduling change targets concurrency only.

## CAT-05 | Approach and measurement follow-up

3325e057 aligns approach and planner height limits. A 7.55 stud ridge qualifies and a 12.05 stud ridge fails. d2835f47 skips unreachable cover during the retry interval and slow tell. At speed 14 and 0.4 s left to wait, a six-stud approach is too short and a twelve-stud approach still gets a probe. Flight, CatchLag and Encounter passed 44/44. rbx-check passed format, lint, types, 575 compiles and build.

4a656a01 fixes offline measurement. The old sampler could let the owner walk for up to another 100 ms after touchdown. It now interpolates the owner position within the simulated tick using time elapsed in each stage and counts immediate net range at landing. This assumes linear travel inside the tick. Further re-entry is sampled every tick. Identical flight counts and decision counts before and after measurement correction. Moon Maid's median gain changed from 4.1 to 7.2 studs. Standalone StyLua differences in this tool match the baseline exactly.

Reproduce with `lune run tools/sim/catch_sim.luau --twist flight --cover --felt --runs 5` (pullfinal and flighttime). All ten species flew. Of 200 chases, 49 included flight, 53 flights in total, up from 49 flights before approach changes. Air time 1.13–1.46 s. No arc or landing faults, stuck runners or ticks inside obstacles or outside bounds. One crossing per span at most. Of 6,343 decisions, 4% rejected at least one line for insufficient run-up, down from 8%. 96% saw at least one line without a span.

| Species ID | Chases with flight / 20 | Median gain in studs |
|---|---:|---:|
| manta_glider | 10 | 15.1 |
| moon_owl | 4 | 10.3 |
| sir_briar | 8 | 7.1 |
| solar_phoenix | 6 | 1.8 |
| moon_maid | 9 | 7.2 |
| cloud_courier | 2 | 0.0 |
| ice_wyvern | 3 | 4.4 |
| aurora_princess | 1 | -0.5 |
| cloud_crane | 5 | 0.7 |
| seraph_owl | 1 | -1.7 |

Exit 1. Nine species miss the 50% frequency target, eight miss the ten-stud median gain, and Manta's 7.6 s p90 return exceeds 6 s. Keep CAT-05 open. Check real approach angles and detours, retest with 200 seeds per profile and species, then verify flight routes on the live geometry and scheduling with 16 simultaneous runners.

## CAT-05 | shorter climb and rounded shoulders, 13 December

The new climb reaches its plateau at 32% of flight time. Lower probes split each rounded shoulder in two and upper probes follow bounding tangents. The 10.9-stud test ridge now permits a 16-stud landing. A second fixture still exercises the 14-stud opening between invalid 12- and 16-stud attempts. Lune passed 46 tests in Flight, CatchLag and Encounter.

Repeating the five-seed cover smoke across four profiles and ten species raised flights from 55 to 81 in 200 chases. No stuck, landing, clearance or boundary faults were recorded. Four species reached 50% frequency. Only Manta met the ten-stud median gain goal, down from two. Its p90 return was 6.7 s. Exit 1. A follow-up that ignored adjacent blocked rays when scoring cover caused a Solar Phoenix timeout and was discarded. Do not close CAT-05 or extrapolate from the small sample. Local logs end in 194flightfelt-824 and r32cover-54.
