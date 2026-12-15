# Biome rewards and flight over cover | 13 December 2026

## Economy

7f2d17da adds an optional combined test to the [previous event study](../joint204.md). The standard economy simulation still omits biome claims. The new option reads the live milestones at 5, 10 and 15 species, paying 2%, 3% and 5% respectively. The one-time payout at ten uses the previous exhibit rate with an active Rush and excludes the activity multiplier. Catch rewards and the minimum Core payout stay separate. This exercise assumes automatic merges, best lineup management and immediate use of earned boosts. In play an earned item stays in Items until activated.

Independent review found Full Gallery could lag behind a slot purchase until another catch. A seeded regression test now awards it on filling the tenth slot. A second test checks unique claims, the coin ceiling and unchanged catch rewards. Duplicate album flags and a nonnumeric unlock cost now exit 1. All 92 Node tests passed. Independent replay of seed 1027 with album claims, automatic merges at zero seconds and all comets reproduced immediate Full Gallery eligibility at 3171.364 seconds. The next Core payout at 3335.884 seconds was 222,600,077 Coins plus the pet payout of 382,500.

Run each command with the same 50 starts at seeds 1000 to 1049, novice tracing, three seconds per merge, every available Core Ice and no comets. Each profile runs for 14 hours. The last two rows are experiments only.

~~~sh
node tools/sim/evolution_pacing.mjs 50 2 3 1000 --events=core
node tools/sim/evolution_pacing.mjs 50 2 3 1000 --album --events=core
node tools/sim/evolution_pacing.mjs 50 1.85 3 1000 --album --events=core
node tools/sim/evolution_pacing.mjs 50 2 3 1000 1250000000 55000000000 --album --events=core
~~~

Median minutes from handoff for the free profile

| Trial | Forge | Grotto | Polar | Sanctuary |
| --- | ---: | ---: | ---: | ---: |
| Without biome claims | 55.2 | 96.2 | 201.7 | 440.8 |
| With biome claims | 55.2 | 93.2 | 184.0 | 394.0 |
| Claims with x1.85 per star | 55.0 | 96.1 | 191.9 | 408.9 |
| Claims with higher entry prices | 55.2 | 94.5 | 187.8 | 403.1 |
| Target | 55–80 | 108–156 | 216–300 | 420–570 |

With claims, 44 of 50 free players reached Sanctuary before their first Legendary or higher including Core grants. In the first two trials no free, all-pass or forced x24 player hit the balance limit. This sample does not include the known stress case at seed 1198. Neither trial tuning brings all three late areas into range. No prices, drop rates or income multipliers were changed here.

## Catch

33d6edac accounts for the direction a flyer actually turns when one side of a broad turn is obstructed. A mirror test covers a wall nine studs away and reduced turning on ice. A second test covers flying over the same obstruction twice and trying again from another position. A different obstruction is still available. The identity comes from existing probe hits, with no extra casts. Unidentified gaps do not have a stable obstacle key.

The initial general version missed one of 180 chases in zone 7 with gear three levels behind. The final version limits the scoring change to flyers. The focused rerun caught 180 of 180 including all 30 Phantoms, with the original Phantom median of 28.3 seconds and p90 of 36.2. The earlier full run also flagged 32 stun path checks. It predates this restriction and the repeat-crossing fix. Repeat the full gate before sign-off.

Studio Edit matched all 604 served scripts and drafts at 33d6edac. Detached cases passed 47 Catch and 39 Flight checks, with one offline-only source check skipped. The live map and mobile controls remain unverified.

In the isolated rerun, all 104 offline cases in Catch, Flight, CatchLag, Encounter and Slick passed. The [paired flight gate](flight.md) at 33d6edac uses `lune run tools/sim/catch_sim.luau --cover --runs 30`. It exits 1. All 2,640 chases ended in catches. Across 1,320 flight-enabled chases there were 634 flights with zero landing or arc faults, sticking, or invalid ticks. No single span was crossed more than twice. Compared with [r209](../r209/flight.md) path failures dropped from 48 to 37 and all failures from 66 to 55. Kilncoil went from 47% to 55% of chases with flight, but its median gain of 8.006 studs is short of ten. Keep CAT-05 open.
