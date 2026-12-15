# Progression and Forge Net 20 | Independent offline QA | 2026-12-13

Reviewed `d64e2dc0` against launch plan revision 209, [decisions 205 and 206](../../design/DECISIONS.md), [unlock windows](dec12-184/thaw/r213/README.md) and the ring portion of CAT-03-AC1. No game code, balance, account or place changes. The numbers below describe test data.

**Three progression risks remain.** With the equipment the free simulator bought, most Grotto entries required less Common contact than Forge entries. The model also showed long gaps between purchases. At very high exhibit rates the numerical cap can cut an hour of storage to seconds. The arithmetic checks passed. Recheck these cases before changing income or Net prices.

## Later unlocks and actual purchases

[Paired replay](progression-366c/purchases.mjs) uses 800 starts from seeds 8200–8999. Free player, novice overheat model, achievements, tool upgrades, pet bonuses, every Core Ice with warmth, automatic Bestiary claims, three seconds per merge. Stop at Scar or 14 hours. Unreached unlocks remain above the horizon in the median. Compare contact times within the same start at consecutive unlock purchases. This is a standardized Common runner with uninterrupted contact and no temporary or pet rate bonuses. Two missing Scar pairs are excluded only from contact and equipment statistics.

| Unlock | Target minutes | Observed median | Median Net / Speed | Median contact | Shorter than prior zone | At least 1.1 s longer |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Forge | 55–80 | 56.8 | 16 / 25 | 4.019 s | 741/800 | 2/800 |
| Grotto | 108–156 | 114.7 | 20 / 32 | 4.157 s | 543/800 | 0/800 |
| Polar | 216–300 | 221.5 | 26 / 41 | 4.057 s | 291/800 | 0/800 |
| Radiant Scar | 420–570 | 428.6 | 30 / 47 | 4.831 s | 0/798 | 1/798 |

All four consecutive 200-seed groups also met each unlock window. The narrowest group reached Scar in 421.8 minutes. In the first group, the base, album-only and combined routes reached Scar at 559.0, 520.4 and 421.8 minutes. The continuous-contact variant gave 557.5 base and 427.6 combined. These are sensitivity comparisons on the same seeds. Median-to-median changes can differ in sign from most individual pairs because players buy whole levels at different times.

**P2 gameplay risk.** CAT-03-AC1 uses gear matched to each zone. That ring check passes at 8.792, 9.982, 11.165 and 13.546 seconds. Players can buy gear ahead of those targets. Keep a paired purchase comparison alongside the matched test. Check a real mid-Forge and Grotto chase at these levels before deciding whether later difficulty needs to rise more. The 1.1 s column is diagnostic on purchased gear. The plan applies it only to matched gear.

### Purchase gaps

**P2 pacing risk.** Passing all unlock windows leaves long stretches without an upgrade. The table gives the median of each start's longest completed interval between purchases or unlocks. It omits any unfinished interval at the horizon. The two cohorts differ in both seed range and optional systems, so the difference is descriptive. The combined replay stops at Scar unlock.

| Zone | Advisory limit | Standard median | Standard P90 | Most frequent end | Combined median |
| --- | ---: | ---: | ---: | --- | ---: |
| Forge | 10 min | 25.0 min | 38.5 min | Grotto unlock | 14.8 min |
| Grotto | 10 min | 44.3 min | 52.9 min | Net | 29.6 min |
| Polar | 15 min | 61.9 min | 88.0 min | Net | 49.5 min |
| Scar | 15 min | 3.89 h | 5.20 h | Solar Forge | Unmeasured |

Use these waits to select late playtest checkpoints. Long upgrade waits and quick contact coexist. Cutting all pet income to slow catches could lengthen these waits further. The current model does not establish whether players find other rewards satisfying during the gap.

### Forge Net 20

708/800 bought Net 20 in Forge and 92 in Grotto. The existing 1000–1199 combined replay independently gave 165/200 in Forge with median Speed 31. Net 20 costs 124,303,108 Coins. Buying through Net 20 and Speed 31 totals 232,392,709 and 269,882,404 Coins respectively, compared with the next 1.9B unlock. These are separate tracks and exclude other spending. Across all levels Net costs 490,464,080,996, Speed costs 918,855,524,430 and Beam costs 227,633,168. Each tool row costs 1,137,229,709,840. The eleven heater upgrades total 9,016,409,157,409,000, above the wallet limit in aggregate. Each individual purchase fits.

| Speed 31 in Forge | Reach, studs | Common contact | With ×2.4 ring rate |
| --- | ---: | ---: | ---: |
| Net 19 | 12.7 | 3.195 s | 1.499 s |
| Net 20 | 13.0 | 3.081 s | 1.473 s |
| Net 21 | 13.3 | 2.976 s | 1.449 s |

At Net 20, Speed 20 takes 3.457 s and Speed 48 takes 2.936 s. The upgrade note in `UpgradeLogic.luau:259–261` shows the direct rate component rising from +114% to +120%. At Speed 31 the actual saving is 0.114 s unboosted and 0.026 s at maximum rate. `CatchLogic.luau:272–280,371–389` reduces the advantage more than three gear steps ahead and tapers contact times below two seconds. Net reach continues to rise. The prior undamped calculation of 1.69 s for Speed 31 / Net 20 does not describe this build.

At Speed 48 and Net 30 with the full ×2.4 boost the fastest species took 1.309, 1.426, 1.590 and 2.006 s in the four late zones. The fastest Birch case was 1.048 s. All 156 species stayed above one second and improved with each Net level at Speed 48.

### Timed chases

For each row run `lune run tools/sim/catch_sim.luau --gear N --speed S --runs 40 --encounters IDS`. Median seconds include approach and lost contact. Each species and gear combination ran in pursue and dodge modes with the same 40 seeds, giving 1,440 chases across 18 combinations. Both modes gave the same medians here. Each caught 40/40 with no stuck count. These are ordinary encounters with no flight coverage and do not sign off the separate loop checks. The near-matched Forge example still counted 18 loops in one 40-run arm.

| N / S | IDS | Median seconds in order |
| --- | --- | --- |
| 12 / 19 | ember_salamander | 10.2 |
| 15 / 25 | ember_salamander | 5.4 |
| 20 / 20 | ember_salamander,cinder_chick | 4.5, 4.4 |
| 19 / 31 | ember_salamander | 4.1 |
| 20 / 31 | ember_salamander,cinder_chick,magma_slime,forge_golem_pup | 4.0, 3.9, 5.0, 6.5 |
| 21 / 31 | ember_salamander | 3.8 |
| 20 / 32 | ember_salamander,cap_toad | 4.0, 5.1 |
| 26 / 41 | snow_penguin | 5.0 |
| 30 / 47 | gilded_slime | 5.7 |
| 30 / 48 | ember_salamander,cap_toad,snow_penguin,gilded_slime | 3.1, 3.7, 4.4, 5.7 |

## Income and storage limits

[Production probe](progression-366c/production.luau) loads the real shared modules through Lune. [Comparison](progression-366c/check.mjs) checks the economic simulator against those outputs. `EconomyLogic.luau:300–315` uses biome base × rarity × 2 per star above one × Spark. Bases in order are 1, 10, 100, 925, 8,500, 85,000, 850,000 and 6M. Rarity factors are 1, 1.5, 3, 45, 135, 360, 960, 2,560 and 6,800. Spark ranges from 0.85 to 1.25. Fairy exclusions remain zero. Size and visual variant did not raise income, and the ordinary catch reward before Coin bonuses equals 15 seconds of income.

**P2 storage risk at extreme holdings.** `ExhibitLogic.cap` correctly limits storage to the lower of rate × duration and 9,007,199,254,740,991 Coins. A 3,600-second collector starts losing duration above 2.502 trillion Coins/s. Times below divide capacity by the constant rate. One-second accrual steps verified the resulting balance from empty using five-star S+ duplicate pets. Only one copy contributes its talent. The 10-slot case uses the computed talent without temporary boosts. The 14-slot case combines extra slots, double Coins, festival, Live Coins, Income Rush, Live Income, computed talent and an eligible active window. The product capped at ×24 in every boosted row.

| Pet | 10 copies, Coins/s | Time to full | 14 copies at ×24, Coins/s | Time to full |
| --- | ---: | ---: | ---: | ---: |
| Solar Phoenix | 1.632B | 3,600 s | 54.8352B | 3,600 s |
| Grotto Hydra | 65.28B | 3,600 s | 1.462272T | 3,600 s |
| Aurora Leviathan | 652.8B | 3,600 s | 14.62272T | 615.97 s |
| Lanternwhale | 13.056T | 689.89 s | 274.176T | 32.85 s |

Even with one-star C Lanternwhales at ×24, two fit the hour, three fill in 3,066.18 s and fourteen in 657.04 s. These are fixed-rate boundary cases. They do not estimate the odds of those holdings or imply hour-long boost uptime. The pre-existing `exhibit_curve.luau:44–48` combines the Coin cap with Income Rush and omits Live Income. Use the full stack when checking effective capacity. Preserve the safe integer limit and verify that the collector UI communicates the actual remaining capacity at high income.

The separate 200-start forced stack with Core, album, merges and Live Income stayed under the limit over 14 hours. Largest wallet or collector balance 4.168e15, projected 4.631e15, no cap hits. This acquisition route does not exercise prebuilt high-end exhibits. The merge sweep checked 18,720 cases. Consuming three earning pets from the exhibit without replacements lowered income in 608 cases each for C/C/C, S+/F/F and S+/C/C. Reserve depth matters when evaluating upgrades.

## What the gates cover

| Check | Result and limits |
| --- | --- |
| G1 | Passed 10/10 free windows and 10/10 farm-zone comet windows. Free Scar median 9.26 h, 8.47 h at every Core. All-passes Scar 4.91 h. The all-passes table reports nine misses when compared with free targets. Those targets apply to the free profile. |
| G2–G6 | G2 retired. G3 Field Notes inside limits. G4 ×24 stress wallet 3.62e15, continued play 3.58e15, collector 1.03e15, free peak 4.32e13. G5 Birch Legendary Income talent at eight hours adds 16.5M/s. G6 no heater skips, at most one heater early for any class. |
| ECO-01-AC2 and purchase waits | Passed 89 s, 2.6 min and 3.3 min against the four-minute criterion for zones 1–3. The tighter advisory assumptions still flag Amber, Pine and all four later zones. |
| CAT-03-AC1 ring and upgrade prices | The two language implementations agree on 24,304 Common runner cases covering 8 zones, 49 Speed levels, 31 Net levels and both rate settings. Each Net level improved contact. All 137 purchase prices across nine tracks matched exactly, increased along their tracks and had no further price at maximum. |
| Production income and collector math | All 7,020 cases across 156 species, five stars and nine Spark grades matched. The 12 extreme pens also matched on storage using the multipliers computed in Luau. This checks the JS collector calculation separately from the route's assumptions about which bonuses are present. |
| Studio, UI, actual player behavior | Open. Eight player or engine cases skipped by design in the offline suite. No evidence here of pickup behavior, on-device control, network latency, ownership, pass conversion or observed player pace. |

### Reproduction from the repository root

| Commands | Observed |
| --- | --- |
| `node tools/sim/economy_sim.mjs --check` | 200 starts per main profile, exit 0, “Gate failures: none.” |
| `node --test tools/sim/economy_model.test.mjs` | 86 passed |
| `lune run tools/sim/run_specs.luau --dom Economy.spec Upgrades.spec Catch.spec Exhibit.spec Activity.spec Spark.spec PetMeta.spec FairyEconomy.spec` | 138 passed, 0 failed, 8 skipped across Activity, Exhibit, Spark and Upgrades. Initial selection with `Bonus.spec` returned `Unknown test suites: Bonus.spec`. Corrected suite used above. |
| `node docs/qa/progression-366c/check.mjs` and `node docs/qa/progression-366c/purchases.mjs` | Production comparison and 800 paired starts passed. Both Node syntax checks and StyLua check of the Lune probe passed. |
| `node tools/sim/biome_pacing.mjs 200 8200`, repeated with `--perfect-contact` | 200/200 arrivals per route in each replay |
| `node tools/sim/net_progression.mjs --combined` and `lune run tools/sim/catch_stack.luau` | 200 current purchase histories and 156 species |
| `lune run tools/sim/exhibit_curve.luau` and `lune run tools/sim/exhibit_stack.luau` | 18,720 merge cases, seven accruals, five HUD changes in the offline harness |
| `node tools/sim/evolution_pacing.mjs 200 2 3 1000 --album --live-income --stress-only --events=core` | ×48 before the cap, no actual or projected hits and no final collection at cap |
