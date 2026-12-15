# Pet cards and trace contact | 2026-12-13

## What players can tell apart

[Actual 64 px views](blind.png) | [Otter and marten](otter-marten.png) | [Owl](owl.png) | [Five stars](owl-five.png) | [Remaining pairs](flags.png) | [Measurements](summary.json)

At 93750c51 the swimming otter has a low, wide rudder tail, pale whisker pads and a shell below its chin. The marten carries its brush above its back. Moon Owl has a broader face and a pair of open wings with gold points. The final wings measure 5.85 studs across at base and 6.42 at five stars. The first trial was too wide at five stars. The models use 34, 26 and 30 parts respectively.

Each pair of rows in the card sheet shows before and after, on light and dark backgrounds. The first set shows Ripple Otter, Pine Marten and Tunnel Ferret. The second shows Moon Owl, Snow Penguin and Capling. These are offline renders in the card camera. A player identification test is still needed.

| Pair | Before | After |
| --- | ---: | ---: |
| Ripple Otter / Pine Marten | 0.8494 | 0.7488 |
| Moon Owl / Hootlet | 0.8228 | 0.6650 |
| Moon Owl / Snow Penguin | 0.7958 | 0.5801 |
| Moon Owl / Shrine Sparrow | 0.6364 | 0.7535 |

The three-view average hid similarities in the card camera alone. Alpha mask overlap of at least 0.80 at this angle fell from 26 to 20 pairs among 12,090. No new pair crossed the threshold. The highest three-view mean remained 0.7896. Of 936 exports only the intended three species changed. Reused masks for the 153 unchanged species match the original pair scores. All twelve appearances for each animal passed geometry checks. An independent check verified fit at four ice sizes and 24 motion checks at 30 Hz.

## Single stroke diagnostics

Run `lune run tools/sim/trace_sim.luau --only pass --passguide --passheat --check`. The new diagnostic counts each eligible line exactly once. A line needing a return is grouped by its least committed sample. Zero can include warm-up that never committed. A final hold only counts if the actual release position covers every remaining sample.

| At reference speed | Opened | Final hold only | Zero | Above zero to below 90% | 90% or higher still open |
| --- | ---: | ---: | ---: | ---: | ---: |
| Mouse | 61 | 376 | 0 | 654 | 85 |
| Touch | 10 | 94 | 0 | 1023 | 49 |

This corrects the touch count inferred from rounded output in r213. The two checks still fail. Mouse opened or within reach on release is 37.2% against 98%. Including last holds, 175 mouse and 68 touch lines retained only slivers. At 1.35 speed no lines opened, as required. At 0.80 speed 14 mouse and 355 touch lines needed a return. At 0.70 the counts were 8 and 131.

With `--passfactors` an ideal pass opened 99.8% for both inputs. Pixel rounding alone reduced this to 70.1% mouse and 0% touch. Jitter alone yielded 78.0% and 12.9%. An offline 23 ms position filter capped at 0.65 px reduced the ideal touch result to 79.1%, and left 1,075 touch lines needing a return with all factors. Discarded. The original hand, contact, warm-up, heat, 98% local threshold, speed and gate remain intact.

## Flight trials

Six focused samples of 64 chases each with `--cover --felt --runs 16 --focus <species> --windows`. Counts show chases with a first loop. This short comparison cannot replace the [paired gate](../r214/flight.md).

| Trial | Moon Maid | Solar Phoenix | Sir Briar | Kilncoil | Cloud Courier | Seraph Owl |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Current | 47 | 40 | 43 | 28 | 32 | 28 |
| Move outward after flight | 51 | 46 | 47 | 30 | 37 | 28 |
| First turn memory and pull | 47 | 45 | 44 | 30 | 34 | 24 |
| Preserve exit heading | 50 | 44 | 40 | 29 | 36 | 31 |
| Unwind turns | 50 | 43 | 43 | 26 | 33 | 30 |

All four trials regressed at least one species. Median Seraph Owl flight gain fell to 9.529 and 8.572 studs on the last two trials. The final trial also missed the frequency floor at 40.62%. None were integrated.

## Six species in the card camera

[Original on the left, changes on the right](six-cards.png) | [Ox and piglet](piglet-ox.png) | [Ember and newts](ember.png) | [Remaining pairs](flags-six.png) | [Scores](summary-six.json) | [Budget check](budget.png)

At 93750c51 the connected Edit session matched all 606 scripts and buffers. The detached geometry suites passed 204 expectations across 36 models. The 72 motion checks found no discontinuity. Six trade preview fits and 588 eye visibility rays passed. These are detached measurements. The pictures here are offline renders.

At 8a1b4188 Coal Piglet has folded ears and a broad upturned muzzle. Musk Ox has low horns and higher shoulders. Their card overlap went from 0.839 to 0.754. Ember Salamander has a swept dorsal sail and a curved, warm-tipped rudder. Its overlap with Lantern went from 0.850 to 0.633, with Glow Newt from 0.848 to 0.671. All 936 exports were regenerated at equivalent art commit 5bb51282. The card comparison leaves 15 pairs over or at 0.80, down from 26, without any new crossing. The highest three-view mean is 0.7896.

The new silhouettes initially put Forge and Sanctum above the 1,250 projected ice-part ceiling. After joining hidden fittings and simplifying gold flecks and ear inlays, the estimates are 1,249.20 and 1,249.33. This is very little free space. The 64 px and 128 px card masks of the four simplified pets stayed identical.

## Combined boosts

Reproduce with `node tools/sim/evolution_pacing.mjs 400 2 3 2000 --album --live-income --stress-only --events=core`. This holds a maximum stack for the whole 14 hours and includes Core, merges and Bestiary claims. It does not estimate ordinary player time.

| Profile | Wallet hits | At risk after collecting | G4 at cap | Peak balance | Projected |
| --- | ---: | ---: | ---: | ---: | ---: |
| x48 before | 20 | 23 | 6 | 9.007e15 | 1.277e16 |
| x24 enforced after all boosts | 0 | 0 | 0 | 5.493e15 | 5.703e15 |

The second column of risks includes accounts already at the limit. The corrected arm agrees with the control without Live Income. No purchase, price or external event was changed. `lune run tools/sim/exhibit_stack.luau` exercises seven one-second accruals and five HUD changes with the server modules and mock dependencies. It checks a fresh trade cutoff and the 43% Album rounding edge. A fresh Rush cannot be consumed while capped. Existing Rushes can be extended. The confirmation states the ceiling for all three durations.

## Catch stacking

`lune run tools/sim/catch_stack.luau` uses all species and each Net level with max Speed. It verifies strict improvements with and without the maximum talent and Live Catch. Only required continuous contact below two seconds is softened. The previously subsecond cases at maximum stack were 17 + 13 + 9 + 6 + 2. No case stayed below one second. The following seconds exclude approach, gaps and misses.

```
zone | fastest species | matched | matched stacked | Speed 31 Net 20 | same stacked | max gear stacked | under 1s at max
birch | birch_fawn | 3.000 | 1.455 | 1.166 | 1.063 | 1.048 | 0
amber | dusty_mole | 4.650 | 1.939 | 1.356 | 1.123 | 1.092 | 0
coral | pinch_crab | 5.830 | 2.429 | 1.622 | 1.190 | 1.139 | 0
pine | striped_skunk | 7.293 | 3.039 | 2.212 | 1.299 | 1.211 | 0
forge | ember_salamander | 8.792 | 3.663 | 3.081 | 1.473 | 1.309 | 0
grotto | cap_toad | 9.982 | 4.159 | 4.222 | 1.785 | 1.426 | 0
polar | snow_penguin | 11.165 | 4.652 | 7.760 | 3.233 | 1.590 | 0
sanctum | gilded_slime | 13.546 | 5.644 | 17.678 | 7.366 | 2.006 | 0
```

Run `node tools/sim/biome_pacing.mjs N FIRST` for each range. Median minutes to the last biome across free simulated runs remain within the 420-570 minute target. The three options are baseline, collector and combined with merges, automatic claims and Core. A handful of long runs still take more than 14 hours.

```
Configured income 925/8500/85000/850000 | seeds 1000 - 1199
Median minutes to amber | coral | pine | forge | grotto | polar | sanctum
baseline 5.3 | 14.8 | 29.9 | 62.5 | 142.8 | 279.1 | 555.6 | arrived by 14h 200 / 200
collector 5.4 | 14.8 | 29.9 | 60.0 | 133.6 | 265.4 | 533.7 | arrived by 14h 200 / 200
combined 5.3 | 15.3 | 29.2 | 56.9 | 112.3 | 223.1 | 433.5 | arrived by 14h 200 / 200
Configured income 925/8500/85000/850000 | seeds 2000 - 2399
Median minutes to amber | coral | pine | forge | grotto | polar | sanctum
baseline 5.2 | 15.1 | 30.6 | 61.4 | 144.1 | 288.0 | 565.2 | arrived by 14h 398 / 400
collector 5.2 | 15.1 | 30.0 | 59.0 | 133.9 | 271.5 | 524.4 | arrived by 14h 397 / 400
combined 5.2 | 15.3 | 29.7 | 57.1 | 114.6 | 221.0 | 434.6 | arrived by 14h 400 / 400
Configured income 925/8500/85000/850000 | seeds 3400 - 3799
Median minutes to amber | coral | pine | forge | grotto | polar | sanctum
baseline 5.4 | 15.0 | 30.8 | 61.8 | 142.9 | 282.7 | 558.8 | arrived by 14h 400 / 400
collector 5.4 | 15.1 | 29.9 | 59.5 | 134.1 | 269.1 | 523.8 | arrived by 14h 399 / 400
combined 5.4 | 15.4 | 29.7 | 57.6 | 115.8 | 225.8 | 435.2 | arrived by 14h 400 / 400
```

85 economy model tests passed. 154 focused Luau tests passed with 16 skips. CatchEngine requires Workspace and could not be loaded offline. Formatting, lint, types, compile (604 files), Rojo build, spec guard and 174-feature validation passed. Thirty-one changed files matched the Rojo source tree after sync at 773907e0.

At 773907e0, Astra matched 608 Studio sources and open buffers and passed 62 detached tests. A detached 60 Hz fixture ran the actual refreshRing and ringTick functions with mocked movement and counted simulated grants. Forge at Speed 31 and Net 20 took 3.083 seconds for Ember Salamander and Cinder Chick or 1.483 stacked. Birch at 48 and 30 took 1.133 for Sproutling or 1.050 stacked. Each run produced one grant. Live rewards, latency, all 13 CatchEngine Play tests and one Activity Play test remain unverified.

## Geode Tortoise

[Card sizes](geode-panel.png) | [Views](geode-comparison.png) | [Five stars](geode-fiveviews.png) | [Measurements](geode-summary.json)

At b4efb586, a fan of mineral shards projects beyond the shell. The same 23 parts retain the original coloration. Card overlap with Fungus dropped from 0.778 to 0.675, Templeback from 0.829 to 0.742 and Barkquill from 0.811 to 0.727. The full set now has 13 pairs at 0.80 or higher without any new pair crossing. Bases of the five-star prisms intersect inside the opaque shell. Five offline ice and geometry tests passed. The full build compiled 605 files cleanly. Before this addition the 47-test art run passed including PetAnimAudit and PetBuilder.

At b4efb586 Astra verified 609 Studio sources and buffers in Edit. The 12 detached models passed 96 expectations. The 0 and 5 star normal forms measured 3.124 and 3.848 studs across the crystals against a 2.309-stud rim in the Studio fixture. Both square trade previews fit and the four centers were visible in geometry checks. No live Play or rendered Studio capture.
