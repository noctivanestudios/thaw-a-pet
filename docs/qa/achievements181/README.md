# Achievement engine and economy

[Studio mock](phone-final-AchievementsEngine.spec.json) passed 5/5 on the latest fixture. The current v5 path still starts the boost immediately. On an isolated in-memory v6 profile, the server checked the two eligible rows twice, awarded one 10-minute and one 15-minute item and left the active timer unchanged. INV-01 owns the actual schema rollout and use flow. No production store was involved.

[Catalogue and reward tests](lune.txt) lists the relevant passing cases followed by the full run total. The four skipped engine cases in the broader run are outside this suite.

## Economy

Extract of the 200-run report from node tools/sim/economy_sim.mjs --check --md (exit 0) on December 12. G2 retired with daily rewards. Extra Coins are simulated accrual and depend on when the player uses Rush. The gates exclude separate sensitivity runs.

| Zone | Achievement Coins (catalogue, unchanged from the Field Notes) | Income Rush extra Coins (median run, accrued in that zone) |
|---|---|---|
| birch | 60 | 0 |
| amber | 1.7K | 0 |
| coral | 52.0K | 0 |
| pine | 1.8M | 0 |
| forge | 95.0M | 281M |
| grotto | 4.0B | 2.8B |
| polar | 144B | 95.6B |
| sanctum | 4.3T | 0 |

- G1: free-profile windows with every rev 55 system on and the rev 106 overheats and tool rows (live model, rev 51 prices, Spark on): 10/10 in range.
- Comets (rev 110, farm zone): G1 windows with comets on 10/10; first Legendary-or-rarer catch 7.09 h (no comets 10.73 h).
- G6 (rev 90 Heat):OK: no heater skipped, no class more than one heater early; free Heat bonus at 20 h +25.0 % (median).
- G2: retired (spec rev 168: the daily reward is removed). G3: Field Notes over their limit: none. G4: ×24 stress wallet 5.46e15, kept playing 5.29e15, collector 3.61e15 (clamp 9.01e15). G5: Birch Legendary ★1 Income talent at 8 h +29.0M/s (rises); for the weakest earner not kept −14.3M/s.
