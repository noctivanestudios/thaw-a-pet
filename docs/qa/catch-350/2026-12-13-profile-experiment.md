# Movement profile experiment, 2026-12-13

The candidate separates the original species movement from the currently enabled action. Ordinary species retain the owner’s faster movement. A flight or stun species retains its own movement while the action is locked, disabled or turned off for a matched simulation control. This is a design choice worth confirming for real players before rollout. The server derives the species from the awarded pet.

No change was made to either the serving checkout or integrated gameplay. I tested a separate copy of `397a2c02` with the serving movement files overlaid. During setup the serving checkout gained the Polar correction. Both comparison copies include it.

The proposed six-file patch is in the isolated scratch directory `C:/Noctivane/Sandbox/thaw-a-pet/profile-397a-probe/serving-movement.patch`. Its SHA-256 is `bb1aa536386cd52427be7427cc31e6bd153d307a685b3730c07dc052b31a135b`. I checked forward application with `git apply --check --whitespace=error` against the original snapshot and reverse application against the candidate. It targets the owner-tuned files after the Polar correction. The clean integrated branch does not have the owner’s speed ramp.

| Input from the serving snapshot | SHA-256 prefix |
| --- | --- |
| src/shared/Logic/CatchLogic.luau | 4487c61988fd |
| src/server/Systems/Catch.luau | 88819485cb75 |
| src/shared/Config/Archetypes.luau | 632b2d0228cd |
| src/shared/Config/EconomyData.json | 9b9a455a7ead |
| tools/sim/catch_sim.luau | 9271cb3b5d9b |
| tests/Catch.spec.luau | b1acfa68ca94 |
| tests/EscapeFelt.spec.luau, unchanged by patch | a3ea4187d644 |

## Offline checks

| Scope | Result | Evidence |
| --- | --- | --- |
| CAT-03-AC9 | Pass | 1,230 chases across five chaser profiles. Rev 155 exclusions unchanged. |
| CAT-05 flight | Pass | 1,320 with flight, 1,320 paired controls. All caught. Across 1,151 flights, zero landing or arc faults and no stuck, inside or outside observations. |
| CAT-06 stun | Pass | 1,440 with the action, 1,440 paired controls. All caught. |
| Focused tests | Pass | 141 passed, 0 failed, 0 skipped, including the new movement and action eligibility regression. |
| Static checks | Pass on changed gameplay and spec files | StyLua, Selene and luau-lsp. Five Luau files including the simulator compiled at O1 and O2 with zero errors and warnings. |
| Entire simulator formatting | Existing drift | StyLua exits 1 on both original and candidate simulator. Comparing the proposed reformats shows only a three-line deletion from the existing formatting diff. |

```text
lune run tools/sim/catch_sim.luau --runs 30
lune run tools/sim/catch_sim.luau --loops --check
lune run tools/sim/catch_sim.luau --cover --runs 30
lune run tools/sim/catch_sim.luau --twist stun --runs 30
lune run tools/sim/run_specs.luau --dom Catch.spec CatchLag.spec Escape.spec EscapeFelt.spec Flight.spec RunnerGround.spec Stun.spec
```

Zone 6 lead flight recorded 10% looped, 0.41 block and 1.14 owner orbits per minute. Cloud Courier flew in 62/120 chases (51.67%), just above the 50% minimum. The stun report matched the earlier clean aa2c1348 output exactly.

The simulator ran with the movement overlay, matching config and original seeds. Missing scratch mounts were populated before running the checks. The server type check used a Rojo sourcemap, the existing Roblox definitions and the corresponding serving WildCrossing, Encounters, EncounterLogic and ProfileStore dependencies. The console warned that automatic sourcemap updates are disabled for this command. No Studio or place build was performed. This is a focused movement experiment. Full aggregate `--runs 30 --check`, live collision, eligibility and kill-switch behavior still need verification after integration.

## Ordinary chase time

All 1,440 matched Common chases completed in each of three copies, using six archetypes, eight zones and 30 seeds per cell. Every zone's ordinary median and 90th percentile matched between the owner baseline and proposed split. The target below is the simulator’s Birch median multiplied by 1.10 per zone. All medians are within 15% of target. Times are in seconds. The complete ordinary reports from both owner-tuned copies have the same SHA-256, `5eadb1f16fdd4f09431531db493b7500a6852e06de3bf11e61283da764a763de`.

| Zone | Target | Clean 397a2c02 median | Serving and split median | Serving and split P90 | Median vs target |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 7.20 | 7.2 | 7.2 | 8.1 | 0.0% |
| 2 | 7.92 | 7.4 | 7.4 | 9.4 | -6.6% |
| 3 | 8.71 | 8.0 | 8.3 | 9.8 | -4.7% |
| 4 | 9.58 | 9.0 | 9.2 | 10.9 | -4.0% |
| 5 | 10.54 | 10.4 | 10.6 | 12.5 | 0.6% |
| 6 | 11.60 | 11.7 | 11.7 | 13.9 | 0.9% |
| 7 | 12.76 | 13.8 | 14.2 | 20.2 | 11.3% |
| 8 | 14.03 | 15.3 | 15.4 | 17.9 | 9.8% |

## Controls by species

I compared a regular archetype with a flight or stun species of identical rarity, archetype and gear, disabling the action for both. Each profile used the same lead chaser and the same 30 seeds per species. The flight field included cover. The comparison ran the simulator’s `chase` function with `twist = false` and either no `speciesTwist` or the original species twist. Stun seeds start at `19000 + 1000 * zone + 1`. Flight seeds start at `60000 + 1000 * speciesIndex + 1` in zone then id order.

The ideal uninterrupted fill time, `1 / rate`, was identical in all 570 pairs. Both runs caught every pet. The table shows actual medians in seconds. The final column subtracts the regular archetype's median from the species control.

| Zone | Species | Action disabled | Ideal | Ordinary | Species control | Change |
| ---: | --- | --- | ---: | ---: | ---: | ---: |
| 3 | inky_octopus | stun | 12.85 | 14.5 | 14.3 | -0.2 |
| 3 | manta_glider | flight | 16.12 | 17.8 | 17.6 | -0.2 |
| 4 | howl_wolf | stun | 16.61 | 18.2 | 18.0 | -0.2 |
| 4 | moon_owl | flight | 15.55 | 17.0 | 16.9 | -0.1 |
| 5 | bellows_beetle | stun | 17.28 | 18.4 | 18.3 | -0.1 |
| 5 | kiln_tortoise | stun | 27.83 | 28.9 | 28.9 | +0.0 |
| 5 | kilncoil | flight | 21.24 | 22.4 | 22.3 | -0.1 |
| 5 | sir_briar | flight | 26.29 | 27.4 | 27.4 | +0.0 |
| 5 | solar_phoenix | flight | 38.07 | 39.3 | 39.2 | -0.1 |
| 6 | fungus_tortoise | stun | 30.92 | 32.0 | 32.0 | +0.0 |
| 6 | glimmeye | stun | 23.67 | 24.8 | 24.7 | -0.1 |
| 6 | moon_maid | flight | 42.19 | 43.4 | 43.3 | -0.1 |
| 7 | beluga | stun | 42.70 | 43.9 | 48.5 | +4.6 |
| 7 | cloud_courier | flight | 46.60 | 48.0 | 47.8 | -0.2 |
| 7 | ice_wyvern | flight | 38.45 | 39.5 | 39.5 | +0.0 |
| 8 | aurora_princess | flight | 52.52 | 53.5 | 53.5 | +0.0 |
| 8 | cloud_crane | flight | 36.83 | 37.9 | 37.9 | +0.0 |
| 8 | radiant_sentinel | stun | 38.88 | 39.7 | 39.7 | +0.0 |
| 8 | seraph_owl | flight | 63.73 | 64.6 | 64.6 | +0.0 |

**Beluga sensitivity.** The 30-run sample was 4.6 s slower with the species profile. The first 200 seeds gave 44.1 s with it and 44.7 s without, a change of −0.6 s. Both caught 200/200. Median time outside the ring was 1.4 and 1.9 s respectively. Keep the small-sample outlier visible in future Polar checks.
