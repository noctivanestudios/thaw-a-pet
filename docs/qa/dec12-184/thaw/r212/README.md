# December 13 | Flying pets and Bestiary rewards

## Income from exhibiting pets

997e36fe adds `node tools/sim/biome_pacing.mjs 200 1000 --album-split`. Repeat with 2000 for the second cohort. Free solo, novice tracing, gear, prompt use of earned boosts, three seconds per eligible merge, every Core Ice and no comets. Each pair below gives medians in minutes for seeds 1000–1199 and 2000–2199. All 1,600 runs reached Sanctuary inside 14 hours.

| Bestiary rewards enabled | Forge | Grotto | Polar | Sanctuary |
| --- | ---: | ---: | ---: | ---: |
| Neither | 55.2 / 56.8 | 102.1 / 102.6 | 201.8 / 202.8 | 430.8 / 431.3 |
| Milestone payout | 54.9 / 55.7 | 96.3 / 99.4 | 197.1 / 197.9 | 427.3 / 413.9 |
| Permanent rate | 55.8 / 55.9 | 97.0 / 99.3 | 187.9 / 187.9 | 386.8 / 384.9 |
| Both | 54.3 / 54.7 | 95.2 / 95.0 | 184.7 / 185.4 | 387.4 / 386.6 |
| Target | 55–80 | 108–156 | 216–300 | 420–570 |

The permanent rate alone brought Sanctuary forward by 44.0 and 46.4 minutes. The one-off payout alone moved it by 3.5 and 17.4 minutes. Unlocks change the subsequent route and random draws, so differences in medians are not additive. Even removing both leaves Grotto and Polar early in this profile. See [the eight combinations of Core, merges and claims](../r211/README.md). No player prices, rewards or drop rates changed here.

ee24bd72 corrects Magnet in the simulator. Switching to a faster follower advances the deadline where appropriate. A slower one keeps the earlier time, and storing the last one discards the timer. The live server samples once a second while simulated time is continuous. The 200-start `node tools/sim/economy_sim.mjs --check` gate passed. Magnet appeared in 42 starts with a median 96 payouts and 31.4 minutes of paired travel saved over 20 hours. The number includes later changes in player choices. `node --test tools/sim/ tools/rbx-cloud.test.mjs` passed 98 tests including the separated rewards.

Two rejected in-memory trials used `node tools/sim/evolution_pacing.mjs 200 1.75 3 1000 --album --events=core` and the same command with 1.6. Polar came at 188.9 and 197.8 minutes and Sanctuary at 401.9 and 420.7. Both commands exited 1. The forced 24x profile had one wallet cap hit and one end-collection risk in each cohort of 200. Free and pass profiles had none. A blanket reduction in the evolution step gives up much of the final form's value without resolving Polar. Retain R204 pending a more targeted test.

## A flight that creates space

5368bafd compares the route from the owner's launch position with the route they still have to walk at landing. Run `lune run tools/sim/catch_sim.luau --cover --focus kilncoil --runs 30`. The earlier probe gave the stationary owner 28.47 extra studs, but a moving chaser recovered a median 21.89 during the crossing.

2594acc6 keeps the checked arc and the original touchdown. The climb takes longer and the level glide accelerates between two short ramps. The delay is at most 21% of air time and the horizontal cap is the lesser of 48 and walk + 8. The descent, air time, collision checks and net radius are unchanged. [Independent review and regression tests](../../../../reviews/2026-12-13-codex-tests-CAT-05.md).

[Full paired results](flight.md) from `lune run tools/sim/catch_sim.luau --cover --runs 30`. The command exited 1. All 1,320 chases with flight and the same 1,320 without ended in catches. Of 675 flights, none had a landing or arc fault, a stuck runner, a tick inside cover or a zone exit. Maximum two crossings of the same span. All 11 species now gain at least ten studs at the median. Kilncoil gained 12.286 studs against 5.516 in [the previous test](../r211/flight.md). The previous test used foot height. The intermediate check with only the motion change gave 12.238.

25 checks still fail, down from 34. Seven species fly in fewer than half of chases. Eighteen results exceed the repetition limits, one more than in the earlier test. These are failed checks across groups, not missed catches. Revisit the approach and turn decisions on repeated paths. Do not lower the release thresholds.

## Kilncoil on a Forge ridge

Isolated Studio replay of a 16-stud crossing at gear 20, seed 1. The 9-stud ridge occupies X 18–22 and Z −10 to 10. The sampled model can cross a ridge even when the server point clears it. [Initial geometry audit](r210-before-nsie-summary.json) covers raw 10 Hz and sampled 30 and 60 Hz at sizes 1.6, 2.1 and 2.6. At 60 Hz the three sizes intersected the ridge in 24, 46 and 66 frames respectively. At size 2.6 the front entered by 2.76 studs during ascent and the rear by 2.65 during descent.


fae90084 adds an eased lift and pitch in CatchController for this species. The tell raises its head. The actual sampled vertical movement determines the bank in the air and the landing holds the tail clear. The correction affects only drawing. [Matched NSIE audit](r210-bank-nsie-summary.json) compares the old p0 and new pbank frames. Zero intersecting frames in all nine size and frequency combinations. Minimum floor clearance 0.5906 studs. This is a controlled axis-aligned obstacle. Live map, raised landings and phone controls require separate acceptance.

| Size | Phase | Before | After |
| --- | --- | --- | --- |
| 1.6 | Climb | [Before](r210-s160-before-climb.jpg) | [After](r210-s160-after-climb.jpg) |
| 1.6 | Crest | [Before](r210-s160-before-crest.jpg) | [After](r210-s160-after-crest.jpg) |
| 1.6 | Descent | [Before](r210-s160-before-desc.jpg) | [After](r210-s160-after-desc.jpg) |
| 1.6 | Landing | [Before](r210-s160-before-landing.jpg) | [After](r210-s160-after-landing.jpg) |
| 2.6 | Climb | [Before](r210-s260-before-climb.jpg) | [After](r210-s260-after-climb.jpg) |
| 2.6 | Crest | [Before](r210-s260-before-crest.jpg) | [After](r210-s260-after-crest.jpg) |
| 2.6 | Descent | [Before](r210-s260-before-desc.jpg) | [After](r210-s260-after-desc.jpg) |
| 2.6 | Landing | [Before](r210-s260-before-landing.jpg) | [After](r210-s260-after-landing.jpg) |

[Side view in Blender](flight.png) | [Studio replay of the client draw path](r210-exact-nsie-summary.json)

The replay exercised the committed draw code through PivotTo and PetAnim.pivotFrom at 30 and 60 Hz. Model lengths were 9.6, 12.6 and 15.6 studs. All six replays had zero cuts and zero intersections. Maximum pivot error was 0.0000055 studs. Detached Studio passed 42 Flight tests and 8 CatchLag tests. The source scan runs only in Lune.

## Integration

Rojo matched 604/604 scripts and 604/604 editor buffers at 71099ade. Both owner windows stayed in Edit. Only the temporary QA session closed. No place publication or production data changes.

After the second review, `lune run tools/sim/run_specs.luau Flight.spec CatchLag.spec Qlt02.spec Overheat.spec OverheatEngine.spec` passed 97, failed 0 and skipped 10. Two Spark checks need a player and eight overheat checks need Play, including one with two players. Three simultaneous players remain necessary for SKL-01. There is no guaranteed silent startup for the extra multiplayer processes. `node tools/rbx-check.mjs` passed format, lint, types, 600 compile checks and Rojo.

The broader run at fae90084 passed 166/166 across Catch, Flight, CatchLag, Encounter, Slick, PetAnim and PetBuilder. It overlaps the later 97-pass set. The final economy gate after 997e36fe passed all standard checks. Plan validation covered 174 features with zero warnings and the revision guard passed from ce91aaed.
