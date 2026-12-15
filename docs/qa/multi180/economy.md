# Economy gates at revision 180

Run with `node tools/sim/economy_sim.mjs --check` on 12 December 2026. Default 200 seeds per profile. Exit 0. The data below are the achievement table and summary extracted from the run. Results are simulations, not live player data. The model assumes immediate use of all available Rush rewards.

The first run failed a three-row tool check and projected 9.31e15 Coins. Since revision 174 only Cooling and Overheat Limit remain. Rewards.luau caps the base multiplier after weather at 6. The G4 stress profile had applied the extra Income Rush factor to catches as well as exhibit income. Commit 998c9453 fixes the simulated cap, the Core Ice minimum and the expected rows. The 46 model tests include weather on and off at the cap. No price or balance limit changed. Event-heavy play and the natural crack shape mix are sensitivity cases outside the baseline. Check progression in those cases before launch.

### Achievements (R28, rev 111)

Income Rush grants (x2 exhibit income, boosts.incomeUntil; Full Gallery at 10 pets on show, Pack Leader at the 5th follow slot (spec rev 168: Week of Thaws went with the daily reward); rev 151: each zone's found12, Deep Research and the 140-found milestone, which gave Embers), median time in (g): gen.gallery 10 min at 71.5 min (200/200 runs); gen.pack 15 min at 4.53 h (200/200 runs); birch.found12 10 min at never (0/200 runs); amber.found12 10 min at never (1/200 runs); coral.found12 10 min at never (19/200 runs); pine.found12 10 min at never (32/200 runs); forge.found12 10 min at never (1/200 runs); grotto.found12 10 min at never (71/200 runs); polar.found12 10 min at never (0/200 runs); sanctum.found12 10 min at never (70/200 runs); gen.research 15 min at 111.3 min (200/200 runs); found140 15 min at never (0/200 runs).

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

## Summary

- G1: free-profile windows with every rev 55 system on and the rev 106 overheats and tool rows (live model, rev 51 prices, Spark on): 10/10 in range.
- Comets (rev 110, farm zone): G1 windows with comets on 10/10; first Legendary-or-rarer catch 7.09 h (no comets 10.73 h).
- G6 (rev 90 Heat):OK: no heater skipped, no class more than one heater early; free Heat bonus at 20 h +25.0 % (median).
- G2: retired (spec rev 168: the daily reward is removed). G3: Field Notes over their limit: none. G4: ×24 stress wallet 5.46e15, kept playing 5.29e15, collector 3.61e15 (clamp 9.01e15). G5: Birch Legendary ★1 Income talent at 8 h +29.0M/s (rises); for the weakest earner not kept −14.3M/s.
- ECO-03 (rev 55 on): zone 8 at 7.51 h (rev 55 off 8.30 h, follow slots not bought 7.85 h); first Legendary-or-rarer catch 10.73 h (rev 55 off 115.8 min); kinds that do not earn a slot at 8 h for the weakest earner: Income, Thaw speed, Catch speed, Catch Coins, Collector, Heat; stale talent slots at 8 h: median 2.
- Free peak wallet max 1.29e14 (limit 1.00e15; runs above: 0).
- Spark mean factor of all catches 1.0230.
- Waits over their limit (accepted for the vertical slice, coordinator 2026-12-04; to be measured in playtests): zone 2 2.5 min (limit 2.0 min, ends with zone 3 unlock); zone 4 5.9 min (limit 5.0 min, ends with zone 5 unlock); zone 5 18.5 min (limit 10.0 min, ends with zone 6 unlock); zone 6 36.7 min (limit 10.0 min, ends with zone 7 unlock); zone 7 54.2 min (limit 15.0 min, ends with Net level); zone 8 2.63 h (limit 15.0 min, ends with Solar Forge).
- One-way trips to a zone entry over 60 s (ECO-01-AC3 gate, spec rev 100: Speed 0..48, 64 studs/s at max): none.
- Field Notes over 1.5 × time in zone (gate): none.
- OVH-03-AC6 (rev 106 / 109, novice hand): overheats per zone, (g) gated: forge 1.3/100 attempts, 1.3 % of farm time; grotto 1.7/100 attempts, 1.7 % of farm time; polar 11.9/100 attempts, 12.6 % of farm time; sanctum 34.8/100 attempts, 34.5 % of farm time; Overdrive everywhere (reported): amber 0.9/100 attempts, 0.7 % of farm time; forge 1.7/100 attempts, 1.7 % of farm time; grotto 3.2/100 attempts, 3.6 % of farm time; polar 14.1/100 attempts, 15.4 % of farm time; sanctum 38.9/100 attempts, 39.8 % of farm time; the same without the tool rows: amber 0.9/100 attempts, 0.6 % of farm time; pine 0.0/100 attempts, 0.0 % of farm time; forge 47.2/100 attempts, 45.9 % of farm time; grotto 48.0/100 attempts, 50.3 % of farm time; polar 87.2/100 attempts, 88.0 % of farm time; sanctum 75.0/100 attempts, 75.8 % of farm time. Zone 8 at 7.51 h (Overdrive everywhere 7.69 h, Normal only 7.45 h, rows not bought 11.85 h, rev 106 off 7.10 h).
- Tool sink share of all Coins spent: free 10.6 % (20.00 h), 11.3 % (first 14.00 h); all passes 10.6 %. Tool levels bought after the next zone's unlock: none.
- Rev 150: species gate held a zone after its Coins in at most 15.5 % of runs (worst P90 wait after the Coins 2.6 min); active play ×1.25 for 180 s from amber: zone 8 8.65 h (rev 149 model) → 7.51 h.
- COR-02 Core Warmth (report, upper bound every event): zone 8 7.51 h → 7.46 h; windows moved out of range: none.
- COR-03 Core Ice rewards (report, every event, rev 156): zone 8 7.51 h → 6.90 h; 4.00 reward pets per hour of play; windows moved out of range: zone 6 Mushroom Grotto, zone 7 Polar Observatory, zone 8 Sanctuary.
- Rev 161 crack shapes (report): zone 8 7.51 h → 7.37 h at the measured natural mix, 7.59 h with the costliest set everywhere; windows moved out of range: zone 7 Polar Observatory / none.
- ECO-01-AC2 (zones 1–3, 4 min): zone 1 86 s, zone 2 2.5 min, zone 3 3.4 min; over: none.
- Gate failures: none.
