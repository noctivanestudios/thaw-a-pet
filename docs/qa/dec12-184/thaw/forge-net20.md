# Obsidian Forge | Net 20 capture time

2026-12-13 | Local, muted Studio Play on an isolated mock | No catch balance change

[Updated R205 projections with current equipment](r213/README.md#net-20-with-current-equipment). The measurements below describe the earlier build.

## Server measurement

Ordinary running prizes with source `thaw`, biome `forge`, gear 12 and no equipped perks. Each run starts at the release call, bypassing the heater and the time spent tracing. The server checked movement and granted the pet at ring 1. Neither the QA instant mode nor a time override was used. The radius was 13 studs and the first 0.38 s of shard animation gave zero fill. The 0.12 s glance can earn fill. One trial per cell, at a starting distance of about 6.7 studs.

| Pet | Speed level | Walk (studs/s) | First fill | Time in range | Grant from release |
| --- | ---: | ---: | ---: | ---: | ---: |
| [Cinder Chick](r198/s3-forge-chick20.json) | 20 | 36 | 0.435 s | 3.220 s | 3.602 s |
| [Ember Salamander](r198/s3-forge-salamander20.json) | 20 | 36 | 0.467 s | 3.237 s | 3.618 s |
| [Cinder Chick](r198/s3-forge-chick32.json) | 32 | 48 | 0.383 s | 1.668 s | 2.050 s |
| [Ember Salamander](r198/s3-forge-salamander32.json) | 32 | 48 | 0.469 s | 1.688 s | 2.070 s |

## Why it feels immediate

Forge expects Net 12 and Speed 19.2. For a Common runner or jumper at these levels uninterrupted fill takes 8.79 s. The current formula gives Net three effects. It increases radius, adds a direct fill multiplier and joins Speed in an exponential equipment adjustment. Speed also improves movement. At Net 20, Speed 20, fill alone needs 3.17 s. At Speed 32 it needs 1.60 s. At Speed 40 the equipment adjustment hits the 0.15 floor and fill takes 1.03 s before skills. A capped +60% exhibit catch bonus reduces that last value to 0.64 s. The four server trials have a multiplier of exactly 1.

The ring can therefore finish very quickly even with healthy server checks. A possible balance change is diminishing returns on the equipment adjustment above the zone target, keeping radius, movement and the gear-matched curve intact. Test against early-zone revisits and late-game progression before changing the model. The owner's exact Speed, target and bonuses are unknown.

## Simulated whole chase

The simulator now accepts the actual Speed level independently of Net. Medians for the pursue bot with 40 seeds per cell, normal size, no skill boost. Its start and approach differ from the four close-range Studio trials. Each cell below caught 40 of 40.

| Net | Speed | Ember Salamander | Cinder Chick | Magma Slime | Forge Golem Pup |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 12 | 19 | 10.4 | 10.3 | 13.3 | 17.7 |
| 20 | 20 | 4.5 | 4.5 | 5.6 | 7.2 |
| 19 | 32 | 3.1 | 3.1 | 3.6 | 4.5 |
| 20 | 32 | 2.7 | 2.8 | 3.4 | 4.2 |
| 21 | 32 | 2.6 | 2.7 | 3.1 | 3.9 |
| 20 | 40 | 2.2 | 2.2 | 2.5 | 3.0 |

```sh
lune run tools/sim/catch_sim.luau --gear 20 --speed 32 --runs 40 --encounters ember_salamander,cinder_chick,magma_slime,forge_golem_pup
```

## Economy simulator correction

The progression model included the gear exponent but omitted the relative rate of the equipped Net. At Net 20 in Forge the new time is the old estimate multiplied by 1.72 / 2.20. The old estimate overstated ring time by 27.9% relative to the server. The discovery model now uses the same correction. At zone-matched gear the multiplier stays 1.

The regression test matches both recorded no-perk rates, 0.3157272243 and 0.6255207260 per second, within 1e-10. It checks every zone at matched equipment and increasing Net above the gear floor. All 62 simulation tests passed. These are simulator edits. They leave the game's rate, movement and rewards intact.

## Optional comparison only

A softer equipment curve could keep the first three effective gear steps above the zone intact. For an advantage of 3 + x, use 3 + x / (1 + x / 2) in the exponent. Leave underpowered gear, the direct Net rate, radius and movement alone. Example continuous Common fill times in Forge with no talents, before the release animation and server tick rounding.

| Net | Speed | Current | Softer exponent |
| ---: | ---: | ---: | ---: |
| 12 | 19.2 | 8.79 s | 8.79 s |
| 13 | 21 | 7.00 s | 7.00 s |
| 16 | 26 | 3.64 s | 3.92 s |
| 20 | 20 | 3.17 s | 3.46 s |
| 20 | 32 | 1.60 s | 3.07 s |
| 20 | 40 | 1.03 s | 2.98 s |
| 30 | 48 | 0.81 s | 2.27 s |

At Net 20 and Speed 32 the same option would lengthen a Birch return from 0.20 to 0.57 s, with no change to Polar or Sanctuary at those levels. The full chase also depends on terrain, target movement and how long the owner remains nearby.

## Paired progression check

The earlier `node tools/sim/net_progression.mjs --paired` run gave [this comparison](r198/net-comparison.log). These are two simulated free routes for each seed from 1000 through 1199. They estimate sensitivity to an equipment change. They do not measure the distribution of human play.

The current bot entered Forge at median Net 15 and Speed 23. Its median Common fill there was 4.61 s. At the Net 20 purchase, median Speed was 31. Only 39 bots were still in Forge and 161 had reached Grotto. Returning all 200 to Forge at their purchase equipment would give a median 1.69 s uninterrupted fill, or 3.08 s with the softer exponent. On the same existing arrival equipment the change would also extend Polar from 2.77 to 4.50 s and Sanctuary from 2.24 to 4.83 s.

Running the entire progression again with the alternative curve moved median Forge access from 59.32 to 59.61 min and Sanctuary from 440.81 to 459.03 min (+18.22 min, +4.13%). Both remain within the respective progression windows. A global adjustment would affect late play more than Forge access. Verify chase feel on late maps and revisits before adopting it. No new rule is enabled.
