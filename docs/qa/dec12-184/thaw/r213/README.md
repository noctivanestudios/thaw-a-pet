# December 13 | Distinct pets, exhibit pacing and flight

## Species in the same view

[Before and after](comparison.png) | [Five-star views](fiveviews.png) | [Measurements](summary.json) | [63 offline tests](geometry.txt)

0d9b0ecd and 99c17a1b integrate the art worktree changes in summary.json. Tide Seal raises a split rear fin. Walrus Pup leans down on wide paddles and carries a heavier neck. Aurora Princess has a wider flared skirt and a clearer crown. They use 19, 22 and 40 parts respectively. No new external assets.

Across 156 species and 936 exports, the mean overlap of three silhouette views fell from 0.8005 to 0.6609 for seal and walrus. The princesses moved from 0.8114 to 0.8014. Three of 12,090 pairs still exceed 0.80. Besides the princesses, they are Barkquill with Geode Tortoise and Forge Golem Pup with Ember Ram. These are candidates for further art passes. Overlap does not measure player recognition.

All 36 combinations of the three models, six variants and two star states passed the focused geometry check. The two motion batches ran 147 cases each. In Studio Edit at 99c17a1b the QA operator matched 604 scripts and 604 buffers against Rojo. Six detached models at 0 and 5 stars each ran 120 frames at 60 Hz with no invalid poses or below-floor parts. Rear flippers rose from 0.406 to 1.490 studs, walrus rear paddles sloped from 0.436 to 0.212, and Aurora's crown band widened from 1.680 to 2.167 across the two stages. All samples were discarded. The pictures above are offline renders.

## Economy model

79810fd8 separates catches, Core grants and merges. Field Notes use the actual prize and its catalogue traits. An ordinary choice cannot see hidden Spark. New fields initialize in clear daylight. Subsequent draws and comets respect eligibility when spawned. A full pen pays whole Coins up to remaining wallet space. Independent review replayed the Pine first fill on seed 1007 and the comet on seed 1004. Both now award Pine Marten. The Bestiary simulator uses live bonus percentages with its historical revision 144 hours and catch counts.

The corrected R204 check missed its Core Ice Grotto floor at 107.6 minutes against 108. With all three optional systems combined the free median for the last gate was 386.9 minutes across seeds 1000-1199 and 384.7 across 2000-2399. Raising unlocks alone to 30M, 1.7B and 55B still gave 415.3 on 800 different starts. Reducing the star step to 1.85 also missed a Grotto window while reducing five-star income by about 27%. Both options were discarded.

## R205 measurements

Run `node tools/sim/biome_pacing.mjs N FIRST`. The baseline uses the novice tracing model, tools and earned boosts. Combined adds automatic Bestiary claims, Core Ice every time and eligible merges with a three-second cost. An arrival beyond 14 hours counts as infinite in the median. These are simulations of free solo play.

| Seeds | Route | Forge | Grotto | Polar | Radiant Scar | Arrived by 14 h |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| 1000-1199 | Baseline | 62.5 | 142.8 | 279.1 | 555.6 | 200/200 |
| 1000-1199 | Combined | 56.9 | 112.3 | 223.1 | 433.5 | 200/200 |
| 2000-2399 | Baseline | 61.4 | 144.1 | 287.8 | 565.2 | 398/400 |
| 2000-2399 | Combined | 57.1 | 114.6 | 221.0 | 434.6 | 400/400 |
| 3400-4199 | Baseline | 62.1 | 142.4 | 282.9 | 558.8 | 796/800 |
| 3400-4199 | Combined | 56.9 | 115.8 | 225.7 | 434.7 | 800/800 |
| 10000-10799 | Baseline | 62.0 | 143.9 | 283.8 | 559.7 | 797/800 |
| 10000-10799 | Combined | 56.4 | 114.9 | 226.6 | 432.8 | 800/800 |
| Target in minutes | | 55-80 | 108-156 | 216-300 | 420-570 | |

The final 800 starts were held out from tuning. Nine baseline profiles did not reach the last zone within 14 hours. The median is a pacing target, not an upper bound for individual players. Compare discovery gates and unlucky routes in player tests.

## Wallet

Run `node tools/sim/evolution_pacing.mjs 400 2 3 FIRST --album --events=core` for FIRST 1000, 2000, 3400 and 6500. Repeat with 800 seeds at 7200 and 8400 and add `--stress-only`. At 8.5M Scar base, seed 2141 hit 9,007,199,254,740,991 Coins with a forced permanent 24x exhibit multiplier. The 6M base cleared all 3,200 forced runs including final collection and projection. The ordinary free and pass profiles in the first four cohorts also stayed below the limit. Seed 2141 now has a regression in economy_model.test.mjs.

For seeds 2000-2399 repeat the 400-run command replacing core with farm and any. Final free medians were 427.0 and 441.7 minutes respectively. Neither strategy reached the wallet limit in any profile. The higher forced peak was 5.714e15 and the higher projection 6.143e15. A forced multiplier for 14 hours deliberately overstates ordinary bonus uptime. None of these runs guarantees headroom indefinitely.

## Pursuit

The rejected turn-memory experiment replaced fading heading changes with actual displacement for flyers. On the same 2,640 paired chases as [the prior run](../r212/flight.md), flight count fell from 675 to 640. Aurora Princess gained only 9.858 studs at the median. All landings and arcs remained safe, but this introduced an additional failed check. The trial was removed.

A separate first-approach experiment gave a confirmed ridge crossing full openness regardless of the two neighbouring rays. Focused 30-run samples reduced Kilncoil's flight share from 51.67% to 47.50% and Cloud Crane's from 30.83% to 24.17%. This experiment was also removed. Keep CAT-05 open.

## Checks

`node tools/sim/economy_sim.mjs --check` passed the 200-start standard gates. `node --test tools/sim/ tools/rbx-cloud.test.mjs` passed 105 tests. `lune run tools/sim/bestiary_sim.luau` passed its data checks. The Achievements, Economy, Zones, ZoneGate, Album, PetMeta, Flight, Exhibit, GreatIce, Shop and CoreIce Lune specs passed 196 and skipped 13 requiring Play. `node tools/rbx-check.mjs` passed formatting, lint, types, compilation of 600 files and Rojo build. The plan validates with 174 features. No new signoff from offline evidence alone.

## Second silhouette pass at 3013859b

[Quills and horns before and after](quills/comparison.png) | [Five views](quills/fiveviews.png) | [Closest pairs](quills/closest.png) | [Measurements](quills/summary.json)

Only Barkquill and Ember Ram changed in this pass. Fan-shaped spines now extend over Barkquill's flanks. Open horn curls frame Ember Ram's ears. Across 936 exports the two target comparisons fell from 0.8034 to 0.7605 with Geode Tortoise and from 0.8021 to 0.7403 with Forge Golem Pup. Two of 12,090 pairs still exceeded 0.80. Barkquill and Prismquill rose from 0.7717 to 0.8084. Aurora Princess and Princess Boris remained at 0.8014. The limit of three art iterations was reached for Barkquill.

All 24 focused geometry variants and both sets of 98 motion runs passed. The broader offline rerun passed 259 tests and skipped 13 engine cases including trade preview. Studio Edit matched all 604 sources and buffers. Four detached models each ran 120 frames, with less than 0.001 stud of leg undershoot. The six spines include flank quills extending from 0.690 to 1.263 studs at five stars. The tips of Ember Ram's twelve horn pieces spread from +/-1.672 to +/-2.344 studs.

## R205 compatibility in Edit

The current prices are 30M, 1.9B and 55B for Forge, Grotto and Polar. The old prices were 23M, 950M and 40B. Achievement grants now pay 600K, 38M and 1.1B. Scar base income fell from 8.5M to 6M, including existing pets. Check player feedback on the associated scaling of Core, Great Ice and legacy Coin amounts before shipping. Paid product prices are unchanged.

The Studio check matched 589 decoded economy values. Biome counts of 17, 17, 17, 17, 20, 21, 20 and 27 add up to 156. The new discovery steps are +1%, +2% and +7%. With ten Birch discoveries and 10 Coins/s, claiming both available steps paid 3,000 Coins and yielded +3%. With the first step already claimed, only +2% remained. Duplicate claims failed. The full fifteen discoveries still give +10%. Partial collections use the updated percentages.

## First thaw and the final stroke

The hand uses the block while the prompt says tap. In focus it follows the first cold sample on an eligible line. The tap projection is absent during trace, including before the fitted line arrives. [Tutorial evidence](../r211/README.md).

At adb0474f both copies of all 604 scripts matched in Edit. At 99.5% the indicator still shows 98%. On a straight stroke and across a closed join, 97% committed plus 4% pending heat kept both warming and hot cues at 98%. A fully committed spot hid the bar. All detached probes were destroyed without moving either user's camera or starting Play.

1cf74290 measures actual final contact before lift, including slivers anywhere on a closed join. A probe never applies Shatter. A square fixture checks the join, a distant 97% sample, and the unchanged original. Run `lune run tools/sim/trace_sim.luau --only pass --passguide --check`. Each row uses the same 1,176 lines. The last column requires moving the beam again.

| Pace | Input | Closed | Hold at last spot | Revisit |
| --- | --- | ---: | ---: | ---: |
| 1.00 | Mouse | 61 | 376 | 739 |
| 1.00 | Touch | 11 | 94 | 1071 |
| 0.80 | Mouse | 598 | 564 | 14 |
| 0.80 | Touch | 365 | 456 | 355 |
| 0.70 | Mouse | 868 | 300 | 8 |
| 0.70 | Touch | 683 | 362 | 131 |

Two gates fail at the reference speed. Closed plus last hold reaches only 37.2% on mouse against a target of 98%. There are 175 mouse and 68 touch lines left with only small remnants. At 1.35 speed zero lines completed, as required. Slower guidance is a diagnostic. It changes no gameplay speed, heat, hit radius or credit.

## Separated tips at e71fce36

After release the client restores the original rim for short isolated gaps. At most an eighth of the path can remain. Every run must fit under one spot, with the two ends of a loop counted together. A long run, a dim line, a held line and a completed cut keep their previous treatment. No new instances, effects or network messages.

The same mouse strokes qualified for 344 cues, including 17 newly covered split lines. Touch qualified for 166, including 44 newly covered split lines. The same two gates failed. No additional catches were awarded. The Beam, TracePath and SideCracks specs passed 72/72. An independent enumerator checked 389,160 four-gap arrangements across straight and closed paths. Format, types, lint, 600 compiles and Rojo build passed.

Edit matched 604 sources and 604 buffers. Three detached checks passed. Two gaps of 0.16 each regained full rims. A joined 0.32 gap kept a thin rim and a 0.24 join qualified. A 97% sample changed from 0.064 to 0.120 width on release. Dim core transparency stayed at 0.85 and the cleared core stayed hidden. Recheck readability and relighting with a real touch stroke in Play. No screenshot was obtained for this cue.

## Net 20 with current equipment

The Net diagnostic used purchases from a simulated legacy curve even when reporting the current ring time. It now follows the current equipment history and checks its final levels against the simulated profile. The paired alternatives keep modern prices. They vary the stated parameters only. The actual ring formula is unchanged.

Run `node tools/sim/net_progression.mjs --paired` and `node tools/sim/net_progression.mjs --combined`. Each used seeds 1000-1199. The second adds Core Ice, merges and Bestiary claims. Numbers are median uninterrupted fill seconds for a Common runner without buffs. They exclude time spent moving into range, losing contact or recovering progress.

| Route | At Forge unlock | At Grotto | At Polar | At Scar | Forge when Net 20 bought | Still in Forge at purchase |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Standard | 4.61 | 4.10 | 4.19 | 4.83 | 3.08 | 127/200 |
| Combined | 4.38 | 4.16 | 4.06 | 4.83 | 3.08 | 165/200 |

Both groups bought Net 20 at median Speed 31. With the same equipment and no diminishing returns on the gear lead, the Forge estimate falls to 1.69 seconds. The first 200 standard starts reproduced the prior 555.6-minute final median. Human catch times still need assessment. See [earlier server recordings](../forge-net20.md).

## Prismquill at 625795b9

[Pair at phone size](prism/paired.png) | [Before and after](prism/comparison.png) | [Five-star views](prism/fiveviews.png) | [Measurements](prism/summary.json)

Prismquill carries a tall three-point gold crest. The pale inner facet keeps its original size at five stars while the outer facets grow. The clean third pass resolved the surface overlap seen in earlier trials. Of 936 exports only Prismquill changed. It uses 36 parts. Overlap with Barkquill fell from 0.8084 to 0.6910. The closest silhouette is now Geode Tortoise at 0.6924. Only Aurora Princess and Princess Boris remain above 0.80. The twelve geometry cases and 98 motion runs passed.

At 625795b9 Studio matched 604 scripts and buffers. Each star state ran 120 frames. The central gold spike grew from 1.640 to 2.788 studs while the pale insert stayed at 1.430. The inset remained aligned within 0.000001 stud. NSIE estimated that gold obscures most of it at five stars. Visible area head-on fell from 49.6% to 8.5%, and at 40 degrees from 40.4% to 8.0%. A detached probe with a 0.105 stud forward shift raised both to roughly their original share. This offset was left out. The five-star model keeps a small pale glint after three geometry passes. Two detached trade preview checks passed 74 assertions, including viewport and badge layering.

## Princess Boris at 981b538d

[Pair at phone size](boris/paired.png) | [Before and after](boris/comparison.png) | [Five-star views](boris/fiveviews.png) | [Measurements](boris/summary.json)

The moustache sweeps beyond the jaw, the beard ends in a point and the smaller wings keep their glints. The dress, serious expression and hair palette remain. Across all 936 exports only sir_briar changed. The comparison with Aurora Princess fell from 0.8014 to 0.7571. All 12,090 normal pairs are now under 0.80. The largest remaining overlap is 0.7896 between Princess Boris and Cloud Courier. A player recognition test is still useful.

Separating axes on the actual wing wedges put wing-to-hair clearance at or above 0.190 studs at base and 0.123 at five stars through movement. Minimum tip-to-bow clearance was 0.0786. Studio Edit matched all 604 sources and buffers and confirmed the #472939 beard, tip and both moustache halves. Both wings rotated 39.6 degrees over 120 frames per model with glint drift below 0.000001 stud. The trade viewport fitted both previews and displayed the five-star badge. These are detached probes. The linked images are offline renders. 15120051 adds a regression for the physical gap above both sides of the bow and its knot, and for each upturned tip.

## Flight memory trial

Keeping every signed turn until the runner turned back yielded 696 flights in 1,320 chases with flight enabled, compared with 675 previously. No landing or arc faults were observed. Three of thirty delayed chases for Cloud Courier ended without capture. Aurora Princess and Seraph Owl lost the ten-stud median at 9.959 and 9.784. The experiment was removed before sync. The [previous 25 failed checks](../r212/flight.md) remain open. Reproduce the accepted version with `lune run tools/sim/catch_sim.luau --cover --runs 30`.

## Final comparison and checks

[Silhouettes 1-55](boris/silhouettes-1.png) | [56-110](boris/silhouettes-2.png) | [111-156](boris/silhouettes-3.png)

In the final normal roster, 41 pairs still score at least 0.75. Test recognition with names hidden, especially Cloud Courier with Boris, Moon Owl with Snow Penguin, and Snow Penguin with Capling. Frame each at phone size using the same camera. A three-view mean can hide a match from one angle.

At 15120051 the 604 Rojo sources and buffers matched in Edit. The three detached PetFairyArt tests passed and all 27 temporary models were cleaned up. Integration passed 141 checks across Flight, CatchLag, PetFairyArt, FairyMotion, Guide, Beam, TracePath and SideCracks. The preceding Prismquill integration passed 76 and skipped the engine trade viewport case in Lune. Detached trade checks are recorded above. Node passed 105 tests. Final build passed format, lint, types, compilation of 600 files and Rojo. Plan validation found 174 features with zero warnings. No additional signoffs.
