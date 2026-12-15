# Event rewards and evolution together | 13 December 2026

The [earlier comparison](rev204.md) isolated evolution. This follow-up tests a player who also goes back for Core Ice and, in two cases, pursues comets. It measures 14 hours of game time per start. It does not measure player retention or the population rate of rare catches.

~~~sh
node tools/sim/evolution_pacing.mjs 200 2 3 1000 --events=core
node tools/sim/evolution_pacing.mjs 200 2 3 1000 --events=farm
node tools/sim/evolution_pacing.mjs 200 2 3 1000 --events=any
~~~

Each command replays seeds 1000–1199 in three groups. The player automatically manages locks, spends three seconds per merge, plays solo with novice tracing, and tries to attend every Core Ice. The median was 56 completed Core rewards. Free and all-pass characters use the achievement boost assumption in the model. The third group gets the maximum combined income factor of 24 continuously. This deliberately exceeds the sustained benefits of the passes alone. The three event strategies reuse seeds, so the 1,800 runs are paired comparisons.

## Median minutes from spawn

| Comets | Grotto, free | Polar, free | Sanctuary, free | Sanctuary, passes | Free comets caught | First Legendary or higher, free |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| None | 102.2 | 199.9 | 429.3 | 230.1 | 0 | 700.3 |
| Farming area only | 98.9 | 199.6 | 429.3 | 230.9 | 8 | 390.9 |
| Walk to any available | 101.7 | 204.0 | 445.0 | 237.8 | 114 | 112.0 |

The last column counts catches including comets and excludes pets granted by Core Ice. Pursuing comets across areas accelerated the first rare catch much more than opening the last area. This is a solo upper bound on comet availability. Do not project the same supply onto shared servers. Free Grotto and Polar are earlier than 108 and 216 minutes with this strategy. Sanctuary remains within 420–570 minutes.

## Legendary or higher in the free group

Keep the whole cohort in the wait distribution. Only players reaching Sanctuary by 14 hours enter the last column. The clock for acquisition includes Core grants. The catch clock records ordinary and comet catches only.

| Comets | Caught by 14 h | Catch P90 / P99, minutes | Acquired by 14 h | Acquisition P50, minutes | Opened Sanctuary before acquiring one |
| --- | ---: | ---: | ---: | ---: | ---: |
| None | 115/200 | >14 h / >14 h | 134/200 | 515.4 | 107/200 |
| Farming area only | 166/200 | >14 h / >14 h | 172/200 | 352.0 | 68/199 |
| Walk to any available | 200/200 | 265.7 / 413.8 | 200/200 | 107.2 | 1/198 |

The farming-area acquisition median is 5 h 52 min. Dedicated solo comet hunting cuts that to 1 h 47 min. This is the clearest source of extra Legendary supply in the comparison. Compare with the [shared-server results](motion-economy.md) before changing rarity. No probability or trading rules changed.

## Largest single wallet or collector balance

| Comets | Free | Passes | Forced ×24 | Forced runs at the limit |
| --- | ---: | ---: | ---: | ---: |
| None | 2.018e14 | 1.204e15 | 9.007e15 | 1/200 |
| Farming area only | 2.063e14 | 1.161e15 | 6.747e15 | 0/200 |
| Walk to any available | 1.496e14 | 1.401e15 | 5.915e15 | 0/200 |

The first command correctly exits 1. At seed 1198 the forced player caught a Transcendent Sphinx Cat after 39,516 s. Its raw rate of 22,412,800,000 added about 538 billion Coins/s under this stress factor. The wallet filled around 46,580 s. A projection made at the final heater predicted only 5.992e15. An instant-merge replay of seed 1098 also reached the limit following a Transcendent Seraph Owl. This tail risk remains open. There was no additional change to earnings or rare rolls. ExhibitLogic.collectible leaves the portion that does not fit in the collector. Direct catch and Core awards report only the credited amount. Further income can still be lost when both stores fill.

## Sensitivity to merge time

With Core and no comets, repeat the first command changing only the third positional number. These are assumed times with instantaneous lock management and duplicate selection. No release delay was imposed on players.

| Seconds per merge | Free Grotto | Free Polar | Free Sanctuary | Forced limit cases |
| ---: | ---: | ---: | ---: | ---: |
| 3 | 102.2 | 199.9 | 429.3 | 1 |
| 6 | 100.8 | 204.7 | 434.7 | 0 |
| 10 | 101.3 | 209.2 | 449.9 | 0 |
| 15 | 105.3 | 215.3 | 452.0 | 0 |

At three seconds per merge, reducing the factor to 1.90, 1.85 and 1.75 still produced the same forced cap case at seed 1198. Free Polar medians were 208.8, 202.7 and 209.8 minutes. Those factors also make one result earn less than two equal earners. Keep 2 and measure actual equipment, action times and merge frequency before changing prices.

## Two payouts on a Core completion

1c6f14e3 models both grants. CoreIce.reward credits the participant share. If a pet is granted, Rewards.release also pays the regular 15-second catch award. The revised tables include both in that order, bounded by remaining wallet space. They keep the event share and pet award separate in the event log. Income Rush changes the share through the exhibit rate. The pet award uses the catch multiplier including weather and the pet bonus. No extra ordinary chase is counted. The model assumes room for the event pet.

## Timing checks

29900fb8 reads event settings from production tables. The simulation now checks unstarted ice at arrival, times the independent work deadline, grants Warmth only after completion in full event runs, and includes an active Income Rush exactly once for the Core payout. The 14-hour snapshot excludes later grants, captures, unlocks and merges. An action can finish after the snapshot.

Before adding the separate pet payout, independent read-only verification found zero late arrivals among 5,596 grants in 100 runs. The counts agreed with timestamped rewards in all 100. Seed 1004 had 55 rewards at the cutoff and 56 at 50,562.853 s. A comet reserved but unfinished paid zero at one millisecond before capture and 45 Coins at capture. All 89 Node tests passed after both fixes including the cloud helper tests. No live account or production controls were used.

The standard 200-start `node tools/sim/economy_sim.mjs --check` passed with zero gate failures. Sanctuary fell from 8.59 to 7.89 hours when the standard player attended every Core event. That gate uses the baseline merge policy. The combined scenarios above exercise a different policy.
