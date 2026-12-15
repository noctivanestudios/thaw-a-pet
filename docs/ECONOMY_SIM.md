# Economy simulation (generated)

Source: `node tools/sim/economy_sim.mjs --check --md docs/ECONOMY_SIM.md` (play model `tools/sim/economy_model.mjs`, tests `node --test tools/sim/`) reading `src/shared/Config/EconomyData.json`, `Config/Biomes.luau`, `HubLayout.luau`, `Logic/ZoneLogic.luau`, `Config/Economy.luau`, the overheat rates `tools/sim/out/overheat_rates.json` (`lune run tools/sim/trace_sim.luau --only overheat --check`), the thaw effort `tools/sim/out/thaw_effort.json` (trace_sim `--only ice07` and `--only shapes`; report variants only) and the Core Ice length from `tools/sim/great_ice_sim.mjs`. Regenerate after any economy, chain, crack or overheat change.

A model of active play, not player data: every time below is what the rules and prices imply for the modelled player (200 seeds per profile unless stated). No player has played this build; the numbers are design targets to be checked against playtests and analytics.

## Play model (ECO-02, Codex full audit 2026-12-04 items 2.3 and 2.7)

- **Exhibit (R7):** a caught pet only takes a free active slot (Exhibit.autoFill / ExhibitLogic.fill); pets on show stay until **Best pets** (ExhibitLogic.best), which the modelled player presses on every pen visit and nowhere else. A bought slot fills with the strongest pet off show. Pets beyond the 14 strongest off show are released (free, R7).
- **Collector (R8):** exhibit income accrues into the pen collector, capped at 60 min of the current income, and reaches the wallet only when collected at the pen. Catch rewards (15 s of the pet's income) and Field Notes go straight to the wallet (spec rev 168: no Daily reward).
- **Trips:** the player walks to pen 1's collector pad when the collector is 95 % full, or when the wallet plus the collector pays for the next zone, the next heater, a useful exhibit slot, a follow slot or a tool row level and the walk there and back is shorter than earning the rest from catch rewards where it stands; there it collects and presses Best pets, then walks back. Purchases follow the old sim's order (zone, heater, then the cheapest of slot, follow slot, tool row level, Speed, Net, Beam, research) and its saving rule (no minor upgrade above a quarter of what the player has while the next zone or heater is within 2×). Route (ECO-01-AC3): pen 1 pad (-147, -91) straight to the lobby gate (167 studs), then the chain's centre line; between trips the player stands in the middle of the zone it farms (220 studs past its entry edge; blocks spread over the whole depth, §3 Placement). Speed = 16 + 1 × Speed level studs/s. Straight lines: real paths are longer.
- **Zones (R13, ZoneLogic.check):** a zone unlocks on chain order and Coins (no heater requirement), after the walk to its frost barrier's prompt; rev 150: with the pet meta also on its species gate (EconomyData `zoneGate`, the section below). Upgrades are bought anywhere from the wallet.
- **Blocks (R1, R2, rev 20 caps):** each zone holds 30 visible prizes rolled as IceSpawnLogic does (class by spawn weight among the classes below their cap in that zone, then rarity, size, variant and Spark); a cracked slot rerolls at once (the 6 s respawn is ignored). The player farms the highest unlocked zone whose Small blocks it can thaw and takes the thawable block with the most pet income per second of cycle (5 s walk and aim + R14 thaw + catch); an open class, warm, shell or Overdrive note takes the best such block first, also as a detour back to an earlier zone once the player can thaw it there. The first block is the FTUE guide's (any thawable block). One player per zone: other players' cracks and takes are not modelled here (crowds: the ECO-03 section). With the rev 55 pet meta on (the gate) a prize's species is drawn as IceLogic.rollClass does, so the rev 38 size-class fallbacks (fitTier: Coral Large Legendary/Mythic, Amber Large Mythic and the like) apply; the rev 55 off columns roll the tier only, as before.
- **Pet income (§3, rev 51):** zone base × rarity × Spark factor (star 1). The rolled size is visual only and the season stamp is gone (the stamp was never modelled); rev 122: the variant is visual only too (still rolled for the notes and titles).
- **Catch time (R19, rev 51, owner: "double all of them, and add a per-zone multiplier"):** the gear factor (full advantage through 3 levels ahead, at most 2 more in the exponent) × the ratio of target to equipped Net rate × the ring seconds at the zone's gear: the rarity's catch midpoint (doubled in rev 51, Common 3 s) × 1.10^(zone − 1) + 1.1 s × (zone − 1) (CatchLogic.ringSeconds). Only the ring is modelled, not the run-up to the pet: measured gear-matched Common chases (`lune run tools/sim/catch_sim.luau --check`) take 6.9 s in Birch and 12.1 s in the Sanctuary, against 3.0 s and 13.5 s of Common ring here.
- **Spark (R26):** every catch rolls a grade from one integer 1–10,000 with the EconomyData `spark` weights; income × the grade's factor (mean 1.0204).
- **Power modes (R43, EconomyData `power`, rev 106 / rev 109; replace the rev 39/44 Overdrive meter):** a block's thaw time is the R14 work × the mode's burst ÷ min(×40, speed × its melt): Normal ×1; Overdrive ×1.5 melt, and a layer melted entirely in Overdrive bursts at 100 % of its line length. *Assumption:* thaw time is proportional to the line length closed, so the burst is 100 % of the time, and the player keeps one mode for the whole block. The modelled player thaws in Normal everywhere, except Overdrive on small and medium blocks once the forge (zone 5) is unlocked (§6 rev 106 / rev 109); Low is never chosen. Overdrive everywhere (every thaw from then) is reported, not gated. **Warm vents (R30, EconomyData `vents`):** 4 % of Forge blocks are warm (×1.2): an assumption (5 vents × π·14² studs over the block band of a 240 × 440 zone ≈ 4.2 %) until a placement run measures it.
- **Overheats (R42, OVH-03-AC6):** per attempt the chance trace_sim measures for the **novice** hand in the block's zone, class and mode (`tools/sim/out/overheat_rates.json`, written by `lune run tools/sim/trace_sim.luau --only overheat --check`; 4 blocks per cell, neutral stats, P 1–3). No meter (chance 0) in zone 1, on Shatter and on brittle ice outside the Low tutorial zone (P = Heat ÷ full-speed heat ≥ 100); the sampled ratios stand in for all metered ice. *Cost (assumption):* an overheat loses 50 % of the thaw's beam time, the 4 s cooldown and 5 s of walk and aim, all added (conservative: they overlap in play); only progress is lost (R42), the player thaws the same block again and keeps its prize. Draws use their own random stream. The block choice prices the expected loss in (attempts are geometric: p ÷ (1 − p) overheats per crack); a block with chance 1 is not thawable for that player.
- **Tool stats (R44):** Cooling c and Overheat Limit l widen the room to capacity × (1 + l) ÷ (1 − c); sustained Overdrive samples for the novice and steady hands are rechecked against this threshold in their own zone, including one Emergency Cooling vent and the Mastery heat discount. The same layouts are replayed at Beam levels 0, 5, 10, 15 and 20 with linear interpolation of failure rates in between. Additional width modifiers, the Mastery corridor and Heat ratios outside the sampled range may move the result in either direction. Other samples use the monotone class and mode curve across zone capacities, clamped to the neutral chance. Pets' tool talents, huddles and Frost aura count when the model happens to have them on show or following (OverheatLogic.stats: pets capped, row added, total capped); the player never seeks them.
- **Tool rows (R44, EconomyData `tool`, sink `Tool`):** cooling, capacity, 7 levels each at 840, 19.0K, 690K, 29.0M, 1.2B, 36.0B, 1.1T; level n opens with amber, coral, pine, forge, grotto, polar, sanctum (n = 1..7). The modelled player buys each row's next level once its zone is unlocked, under the exhibit and follow slot policy (a minor purchase, cheapest first, a pen trip may pay for it, the same saving rule). Columns (a)–(e) and the rev 63 table predate rev 106: they use the modes but no overheats and no tool rows.
- **Weather (R22, WTH-02):** one weather per server from Config/WeatherData (clear 35, snowfall 25, warmFront 15, blizzard 15, aurora 10, thundershow 2), clear first, a new one every 600 s on the day clock's slots, never the same twice, Aurora Night only in a night slot; its own random stream. A thaw runs at the weather of its start (Warm Front ×1.15, Blizzard ×0.9 thaw speed, inside the ×40 cap); a catch pays in its weather (Blizzard ×1.4 catch Coins inside the ×6 coin cap); a prize rolls its variant in its weather (Aurora Night ×2 the Frost, Golden and Crystal chances). Snowfall's 4.5 s respawn changes nothing here (a cracked slot rerolls at once). Every column plays in it.
- **Field Notes (R28):** a note counts only once its zone is unlocked and pays 2 % of the next zone's unlock price once (the Sanctuary: its own price × 30), to the wallet; the player takes a visible block that an open note wants (class, rarity, Spark, variant, warm, shell, Overdrive) when it can thaw it. Notes that depend on species, evolution or where a chase ends are not modelled (marked below).
- **Pet meta (ECO-03, spec rev 55 R35–R38, rev 60 R40):** see the ECO-03 section below for the rules, assumptions and results. Columns and sections marked *rev 55 on* use it; the gate (g) and every section below the pacing tables use it.
- **Not modelled:** offline income, Core Ice (outside its Core Warmth and Core Ice report sections, rev 147 / 156), comets (outside the Comets section, rev 110), the Great Ice (R47, rev 147 / 156b: the Heartwood opens at 70 % of the Overworld, see `node tools/sim/overworld_sim.mjs` for the current solo estimate; at most 2 rewards a UTC day of 300 s of exhibit income each), trading, evolution (every modelled pet stays ★1), Bestiary milestones and research, VIP daily, timed boosts, Hearth on other players, the R31 helper reward.

## Prices (EconomyData.json)

| Step | Zone unlock, rev 44 | Zone unlock, rev 51 | Heater | Heater price, rev 44 | Heater price, rev 51 |
|---|---|---|---|---|---|
| 1 | 0 | 0 (birch) | Pocket Heater | 0 | 0 |
| 2 | 1.5K | 1.0K (amber) | Heat Gun | 100 | 100 |
| 3 | 36.0K | 28.0K (coral) | Thermal Blaster | 900 | 600 |
| 4 | 940K | 640K (pine) | Flame Lance | 13.0K | 8.3K |
| 5 | 32.0M | 23.0M (forge) | Magma Cannon | 270K | 200K |
| 6 | 1.0B | 950M (grotto) | Plasma Reactor | 8.7M | 7.2M |
| 7 | 31.0B | 40.0B (polar) | Star Furnace | 370M | 350M |
| 8 | 950B | 1.2T (sanctum) | Comet Torch | 5.4B | 8.8B |
| 9 |  |  | Nova Lance | 290B | 400B |
| 10 |  |  | Solar Forge | 12.0T | 16.0T |
| 11 |  |  | Aurora Engine | 300T | 3.6Qa |
| 12 |  |  | Divine Sun | 3.6Qa | 5.4Qa |

Price checks (AC6): zone unlocks and heater prices rise at every step; the last heater 5.4Qa is the most expensive purchase and below the 1e18 Coins cap; Spark table valid (weights sum 10,000, factors rise, highest / lowest 1.471 < 1.5); notes rewards present.

## Pacing, free to play (medians, 200 runs each)

| Milestone | Window (§1, rev 39) | (a) Rev 44 rules and prices | (b) Rev 44, size out of income | (c) Rev 44 prices, rev 51 rules | (d) Rev 51 prices, Spark off | (e) Rev 51 prices, Spark on, rev 55 off | **(g) Rev 55 on (G1)** | (f) Current build, live Field Notes, info |
|---|---|---|---|---|---|---|---|---|
| first pet | 15 s–35 s | 29 s | 29 s | 30 s | 30 s | 30 s | **30 s OK** | 30 s |
| Heat Gun (heater 2) | 45 s–110 s | 63 s | 61 s | 69 s | 77 s | 72 s | **69 s OK** | 69 s |
| exhibit full (4 slots) | 30 s–4.0 min | 85 s | 85 s | 98 s | 117 s | 118 s | **117 s OK** | 117 s |
| zone 2 Amber Quarry | 4.0 min–6.0 min | 6.8 min ✗ | 7.0 min ✗ | 7.2 min ✗ | 5.2 min | 5.0 min | **5.2 min OK** | 5.2 min |
| zone 3 Coral Tide | 12.0 min–17.0 min | 15.9 min | 16.7 min | 17.1 min ✗ | 15.2 min | 14.4 min | **14.8 min OK** | 14.8 min |
| zone 4 Pine Gorge | 27.0 min–38.0 min | 33.3 min | 35.1 min | 36.5 min | 29.3 min | 29.1 min | **30.3 min OK** | 30.3 min |
| zone 5 Obsidian Forge | 55.0 min–80.0 min | 66.0 min | 71.3 min | 74.0 min | 61.8 min | 59.6 min | **61.0 min OK** | 61.0 min |
| zone 6 Mushroom Grotto | 108.0 min–2.60 h | 2.17 h | 2.25 h | 2.43 h | 2.19 h | 2.09 h | **2.09 h OK** | 2.09 h |
| zone 7 Polar Observatory | 3.60 h–5.00 h | 3.79 h | 4.12 h | 4.76 h | 4.85 h | 4.58 h | **4.12 h OK** | 4.12 h |
| zone 8 Sanctuary | 7.00 h–9.50 h | 6.86 h ✗ | 7.75 h | 8.78 h | 9.80 h ✗ | 9.25 h | **8.67 h OK** | 8.67 h |

(f) is informational and never gated: what the current build pays, the (g) model without the 0 Field Notes still waiting for a mechanic (). The gate is (g), the design with the notes and the rev 55 pet meta (ECO-03 G1); ZON-03 keeps its planned rewards (coordinator 2026-12-04).

✗ = outside the rev 39 window. Columns (a)–(e) are the full live model (Spark, Field Notes, the rev 106 power modes) without overheats or tool rows. (a) the rev 44 gate: income × size, rev 44 catch times, ECO-02 prices. (b) the same with size out of income (rev 51). (c) all rev 51 rules (no size in income, catch times doubled, the zone catch terms) at the old prices, before the retune. (d) and (e) are the rev 51 prices without the pet meta; (e) was the ECO-02 gate. (g) adds the rev 55 / 60 pet meta (ECO-03) and the rev 106 overheats and tool rows (OVH-03) and is the gate. The season stamp (×1.05, removed in rev 51) was never modelled. Rev 63: in (d), (e), (f) and (g) the first caught pet follows the player and is never on show; (a)–(c) keep it on show, as their rules had it.

## Rev 63: the first pet follows (FTU-01-AC4)

| Milestone | Window (§1) | Rev 51 published (before rev 63) | Model now, first pet on show | **Rev 63, first pet follows** | Change | Rev 55 on (g) |
|---|---|---|---|---|---|---|
| first pet | 15 s–35 s | 27 s | 30 s | **30 s OK** | +0 s | 30 s OK |
| Heat Gun (heater 2) | 45 s–110 s | 49 s | 72 s | **72 s OK** | +0 s | 69 s OK |
| exhibit full (4 slots) | 30 s–4.0 min | 72 s | 98 s | **118 s OK** | +20 s | 117 s OK |
| zone 2 Amber Quarry | 4.0 min–6.0 min | 5.9 min | 5.1 min | **5.0 min OK** | −0 s | 5.2 min OK |
| second pet (no window) | – | – | 52 s | **52 s** | | 52 s |

All columns use the same seeds. The first two model columns have rev 55 off. A missed window in the first-follower column or the G1 column fails `--check`. Record misses in DECISIONS for the owner before changing the balance (FTU-01-AC4).

## Free to play, rev 51 prices, rev 55 on (200 runs)

| Milestone | Median | P90 | Window |
|---|---|---|---|
| first pet | 30 s | 34 s | 15 s–35 s OK |
| exhibit full (4 slots) | 117 s | 2.1 min | 30 s–4.0 min OK |
| Heat Gun (heater 2) | 69 s | 82 s | 45 s–110 s OK |
| firstRare | 52 s | 109 s |  |
| firstEpic | 12.9 min | 60.2 min |  |
| slotBought | 6.7 min | 8.0 min |  |
| heater3 | 2.9 min | 4.9 min |  |
| zone 2 Amber Quarry | 5.2 min | 6.7 min | 4.0 min–6.0 min OK |
| firstLegendary | 8.49 h | 17.64 h |  |
| heater4 | 9.8 min | 12.9 min |  |
| zone 3 Coral Tide | 14.8 min | 18.1 min | 12.0 min–17.0 min OK |
| heater5 | 22.7 min | 26.8 min |  |
| zone 4 Pine Gorge | 30.3 min | 36.8 min | 27.0 min–38.0 min OK |
| heater6 | 45.7 min | 54.8 min |  |
| zone 5 Obsidian Forge | 61.0 min | 72.9 min | 55.0 min–80.0 min OK |
| heater7 | 91.3 min | 112.7 min |  |
| zone 6 Mushroom Grotto | 2.09 h | 2.70 h | 108.0 min–2.60 h OK |
| heater8 | 2.98 h | 3.77 h |  |
| zone 7 Polar Observatory | 4.12 h | 5.17 h | 3.60 h–5.00 h OK |
| heater9 | 6.47 h | 7.95 h |  |
| zone 8 Sanctuary | 8.67 h | 10.44 h | 7.00 h–9.50 h OK |
| heater10 | 12.71 h | 15.28 h |  |
| heater11 | never | never |  |
| heater12 | never | never |  |

| Time | Income/s (median) | In collector | Zone | Heater | Pets caught |
|---|---|---|---|---|---|
| 45 s | 0 | 0 | 1 | 1 | 1 |
| 60 s | 3 | 0 | 1 | 1 | 2 |
| 3.0 min | 11 | 1 | 1 | 3 | 7 |
| 5.0 min | 12 | 476 | 1 | 3 | 9 |
| 10.0 min | 98 | 3.4K | 2 | 4 | 13 |
| 30.0 min | 2.5K | 291K | 3 | 5 | 42 |
| 60.0 min | 69.6K | 8.7M | 4 | 6 | 95 |
| 4.00 h | 16.1M | 13.2B | 6 | 8 | 799 |
| 8.00 h | 210M | 241B | 7 | 9 | 1807 |

Peak wallet within 14.00 h: median 1.61e13, max 1.02e14; runs above 1.00e15: 0/200; wallet clamp 9.01e15 never reached.

### Trips, walking and blocks per zone (free, medians per run)

| Zone | Time in zone (target) | Pen trips | Walking | Walking share | Catches | Blocks thawed by class (mean share) |
|---|---|---|---|---|---|---|
| 1 birch | 5.2 min (5.0 min) | 2 | 102 s | 33 % | 9 | small 74 %, medium 19 %, large 7 % |
| 2 amber | 10.1 min (9.5 min) | 5 | 6.3 min | 63 % | 12 | small 71 %, medium 17 %, large 12 %, core 0 % |
| 3 coral | 15.6 min (18.1 min) | 6 | 9.2 min | 59 % | 24 | small 72 %, medium 20 %, large 7 % |
| 4 pine | 30.2 min (34.3 min) | 10 | 16.5 min | 55 % | 64 | small 78 %, medium 18 %, large 4 % |
| 5 forge | 66.9 min (65.2 min) | 10 | 17.2 min | 26 % | 243 | small 75 %, medium 23 %, large 1 % |
| 6 grotto | 2.03 h (2.06 h) | 7 | 12.4 min | 10 % | 515 | small 72 %, medium 25 %, large 3 % |
| 7 polar | 4.52 h (3.92 h) | 10 | 18.1 min | 7 % | 1154 | small 71 %, medium 26 %, large 3 % |
| 8 sanctum | 11.33 h (open) | 13 | 24.4 min | 4 % | 2567 | small 69 %, medium 27 %, large 4 % |

Zone 8 is open-ended: its row covers the time from its unlock to the 20.00 h horizon of the free runs (or the last heater).

### Longest wait between two purchases or unlocks (free to play)

A wait runs from one purchase or unlock (heater, Beam, Speed, Net, slot, zone; joining counts as the first) to the next and belongs to the zone the player is in when it starts. Per run the longest wait in each zone; median and P90 over the runs.

| Zone | Median | P90 | Limit (§3, assumption) | Most often ends with | Over the limit |
|---|---|---|---|---|---|
| 1 birch | 87 s | 2.2 min | 2.0 min | zone 2 unlock (67 %) | no |
| 2 amber | 2.7 min | 3.8 min | 2.0 min | zone 3 unlock (82 %) | **YES** |
| 3 coral | 3.3 min | 5.9 min | 5.0 min | zone 4 unlock (69 %) | no |
| 4 pine | 6.5 min | 12.5 min | 5.0 min | zone 5 unlock (75 %) | **YES** |
| 5 forge | 20.7 min | 43.5 min | 10.0 min | zone 6 unlock (52 %) | **YES** |
| 6 grotto | 42.9 min | 50.3 min | 10.0 min | zone 7 unlock (34 %) | **YES** |
| 7 polar | 59.4 min | 74.3 min | 15.0 min | zone 8 unlock (38 %) | **YES** |
| 8 sanctum | 3.05 h | 4.58 h | 15.0 min | Solar Forge (100 %) | **YES** |

Free-profile median waits over their limit: zone 2 2.7 min (limit 2.0 min, ends with zone 3 unlock); zone 4 6.5 min (limit 5.0 min, ends with zone 5 unlock); zone 5 20.7 min (limit 10.0 min, ends with zone 6 unlock); zone 6 42.9 min (limit 10.0 min, ends with zone 7 unlock); zone 7 59.4 min (limit 15.0 min, ends with zone 8 unlock); zone 8 3.05 h (limit 15.0 min, ends with Solar Forge).

ECO-01-AC2 (zones 1–3, median longest wait, free, 200 runs): zone 1 87 s, zone 2 2.7 min, zone 3 3.3 min; over 4.0 min: none. Owner's call on waits over 4 min: accepted for now, prices retuned from playtest data in the polish round (DECISIONS 2026-12-05, spec revision 97, owner answers).

### Spark (R26)

Mean factor of all 909,413 free-profile catches: **1.0227** (table mean 1.0204; AC4 1.027 ± 0.01: OK).

| Zone | Mean factor of the exhibited pets (median run, sampled at each Best pets) | Zone unlocked at, Spark off (rev 55 off) | Spark on (rev 55 off) | Spark on / off |
|---|---|---|---|---|
| 1 birch | 1.035 | start | start | - |
| 2 amber | 1.037 | 5.2 min | 5.0 min | 0.975 |
| 3 coral | 1.040 | 15.2 min | 14.4 min | 0.946 |
| 4 pine | 1.052 | 29.3 min | 29.1 min | 0.990 |
| 5 forge | 1.051 | 61.8 min | 59.6 min | 0.964 |
| 6 grotto | 1.051 | 2.19 h | 2.09 h | 0.956 |
| 7 polar | 1.044 | 4.85 h | 4.58 h | 0.945 |
| 8 sanctum | 1.049 | 9.80 h | 9.25 h | 0.944 |

### Power modes, overheats and tool rows (R42–R44, OVH-03-AC6)

**Measured overheat rates** (`tools/sim/out/overheat_rates.json`, `lune run tools/sim/trace_sim.luau --only overheat --check`; 4 blocks per zone, class and mode, neutral stats, P 1–3). The gated hand is **novice** (the honest mouse plus two one-second sweeps off the lines per layer: the clumsiest honest hand trace_sim measures): 163/420 attempts overheat in all its cells. Cells with an overheat: amber small overdrive 3/4, amber medium overdrive 3/4, amber large overdrive 3/4, amber titan overdrive 4/4, amber core overdrive 4/4, coral small overdrive 4/4, coral medium overdrive 4/4, coral large overdrive 4/4, coral titan overdrive 4/4, coral core overdrive 4/4, pine small overdrive 4/4, pine medium overdrive 4/4, pine large overdrive 4/4, pine titan overdrive 4/4, pine core normal 1/4, pine core overdrive 4/4, forge small overdrive 3/4, forge medium overdrive 3/4, forge large overdrive 4/4, forge titan overdrive 4/4, forge core normal 1/4, forge core overdrive 4/4, grotto small overdrive 3/4, grotto medium overdrive 4/4, grotto large overdrive 4/4, grotto titan normal 3/4, grotto titan overdrive 4/4, grotto core normal 1/4, grotto core overdrive 4/4, polar small overdrive 4/4, polar medium overdrive 4/4, polar large normal 3/4, polar large overdrive 4/4, polar titan normal 4/4, polar titan overdrive 4/4, polar core normal 3/4, polar core overdrive 4/4, sanctum small normal 1/4, sanctum small overdrive 4/4, sanctum medium normal 1/4, sanctum medium overdrive 4/4, sanctum large normal 4/4, sanctum large overdrive 4/4, sanctum titan normal 4/4, sanctum titan overdrive 4/4, sanctum core normal 3/4, sanctum core overdrive 4/4. Reported next to it, the steady hand: 65/420 (cells with an overheat: amber core overdrive 4/4, coral titan overdrive 2/4, coral core overdrive 4/4, pine large overdrive 1/4, pine titan overdrive 4/4, pine core overdrive 4/4, forge large overdrive 1/4, forge titan overdrive 4/4, forge core overdrive 4/4, grotto large overdrive 3/4, grotto titan overdrive 4/4, grotto core overdrive 4/4, polar large overdrive 4/4, polar titan overdrive 4/4, polar core overdrive 4/4, sanctum medium overdrive 2/4, sanctum large overdrive 4/4, sanctum titan overdrive 4/4, sanctum core overdrive 4/4). Small samples: a cell of 4 blocks with no overheat bounds the true chance only loosely; the playtest checks it.

| Zone | Capacity (serious errors) | novice: Low | Normal | Overdrive | steady: Normal | Overdrive |
|---|---|---|---|---|---|---|
| amber | 10 | 0/20 | 0/20 | 17/20 | 0/20 | 4/20 |
| coral | 8 | 0/20 | 0/20 | 20/20 | 0/20 | 6/20 |
| pine | 7 | 0/20 | 1/20 | 20/20 | 0/20 | 9/20 |
| forge | 6 | 0/20 | 1/20 | 18/20 | 0/20 | 9/20 |
| grotto | 5 | 0/20 | 4/20 | 19/20 | 0/20 | 11/20 |
| polar | 4 | 0/20 | 10/20 | 20/20 | 0/20 | 12/20 |
| sanctum | 3 | 0/20 | 13/20 | 20/20 | 0/20 | 14/20 |

Tool stats on the hand's worst cell (amber titan overdrive, 4/4): all 7 Cooling and Overheat Limit levels (+42 %, +84 %) widen the room ×3.17 to 31.7 serious errors, where the model gives 0 % (from 100 %).

**Modes used and overheat losses per zone of the block** (all runs pooled; free 20.00 h, all passes 14.00 h). Overdrive share = thaws in Overdrive; saved = thaw time Overdrive saved against Normal per run that farmed the zone (mean); per 100 = overheats per 100 attempts; per hour = per hour of farm time in the zone (walk and aim, thaw, overheats, catch); lost = seconds per run that farmed the zone (mean); share = lost ÷ farm time.

*(g) gated, free*

| Zone | Thaws | Overdrive share | Saved per run | Attempts | Overheats per 100 | per hour | Lost per run | Share of farm time |
|---|---|---|---|---|---|---|---|---|
| 1 birch | 1914 | 0.0 % | 0 s | 1914 | 0.00 | 0.00 | 0 s | 0.0 % |
| 2 amber | 2373 | 0.3 % | 0 s | 2373 | 0.00 | 0.00 | 0 s | 0.0 % |
| 3 coral | 4686 | 0.0 % | 0 s | 4686 | 0.00 | 0.00 | 0 s | 0.0 % |
| 4 pine | 11792 | 0.0 % | 0 s | 11792 | 0.00 | 0.00 | 0 s | 0.0 % |
| 5 forge | 47349 | 98.5 % | 5.7 min | 49440 | 4.23 | 13.03 | 112 s | 3.9 % |
| 6 grotto | 106740 | 97.1 % | 12.5 min | 113727 | 6.14 | 18.43 | 6.3 min | 5.6 % |
| 7 polar | 237544 | 97.4 % | 27.4 min | 265833 | 10.64 | 32.47 | 24.6 min | 9.4 % |
| 8 sanctum | 497015 | 95.8 % | 55.9 min | 634502 | 21.67 | 63.52 | 118.9 min | 18.3 % |

*Overdrive everywhere, free*

| Zone | Thaws | Overdrive share | Saved per run | Attempts | Overheats per 100 | per hour | Lost per run | Share of farm time |
|---|---|---|---|---|---|---|---|---|
| 1 birch | 1914 | 0.0 % | 0 s | 1914 | 0.00 | 0.00 | 0 s | 0.0 % |
| 2 amber | 2373 | 0.3 % | 0 s | 2373 | 0.00 | 0.00 | 0 s | 0.0 % |
| 3 coral | 4686 | 0.0 % | 0 s | 4686 | 0.00 | 0.00 | 0 s | 0.0 % |
| 4 pine | 11792 | 0.0 % | 0 s | 11792 | 0.00 | 0.00 | 0 s | 0.0 % |
| 5 forge | 47576 | 100.0 % | 6.0 min | 49844 | 4.55 | 14.10 | 2.1 min | 4.3 % |
| 6 grotto | 112233 | 100.0 % | 13.8 min | 123813 | 9.35 | 28.51 | 11.1 min | 9.1 % |
| 7 polar | 255027 | 100.0 % | 30.6 min | 296454 | 13.97 | 43.22 | 37.1 min | 12.9 % |
| 8 sanctum | 430483 | 100.0 % | 51.2 min | 623129 | 30.92 | 93.97 | 2.78 h | 27.1 % |

*Overdrive everywhere, free, tool rows not bought*

| Zone | Thaws | Overdrive share | Saved per run | Attempts | Overheats per 100 | per hour | Lost per run | Share of farm time |
|---|---|---|---|---|---|---|---|---|
| 1 birch | 1914 | 0.0 % | 0 s | 1914 | 0.00 | 0.00 | 0 s | 0.0 % |
| 2 amber | 301058 | 99.2 % | 39.8 min | 987900 | 69.53 | 242.22 | 10.22 h | 72.1 % |
| 3 coral | 245273 | 4.5 % | 90 s | 281434 | 12.85 | 42.43 | 32.5 min | 12.7 % |
| 4 pine | 28757 | 15.9 % | 62 s | 33868 | 15.09 | 43.84 | 5.1 min | 14.5 % |
| 5 forge | 2858 | 89.7 % | 29 s | 12599 | 77.32 | 240.13 | 9.0 min | 73.7 % |
| 6 grotto | 1151 | 100.0 % | 91 s | 4232 | 72.80 | 243.16 | 31.3 min | 70.0 % |

*(g) gated, all passes*

| Zone | Thaws | Overdrive share | Saved per run | Attempts | Overheats per 100 | per hour | Lost per run | Share of farm time |
|---|---|---|---|---|---|---|---|---|
| 1 birch | 1202 | 0.0 % | 0 s | 1202 | 0.00 | 0.00 | 0 s | 0.0 % |
| 2 amber | 1462 | 0.8 % | 0 s | 1462 | 0.00 | 0.00 | 0 s | 0.0 % |
| 3 coral | 1898 | 0.4 % | 0 s | 1898 | 0.00 | 0.00 | 0 s | 0.0 % |
| 4 pine | 6826 | 0.0 % | 0 s | 6826 | 0.00 | 0.00 | 0 s | 0.0 % |
| 5 forge | 28076 | 93.9 % | 59 s | 29059 | 3.38 | 12.32 | 47 s | 3.3 % |
| 6 grotto | 70153 | 93.9 % | 2.4 min | 74417 | 5.73 | 20.50 | 3.4 min | 5.5 % |
| 7 polar | 139249 | 95.4 % | 4.7 min | 155838 | 10.65 | 38.16 | 13.1 min | 10.1 % |
| 8 sanctum | 455833 | 94.4 % | 15.1 min | 608708 | 25.11 | 86.36 | 119.8 min | 22.6 % |

*Overdrive everywhere, all passes*

| Zone | Thaws | Overdrive share | Saved per run | Attempts | Overheats per 100 | per hour | Lost per run | Share of farm time |
|---|---|---|---|---|---|---|---|---|
| 1 birch | 1202 | 0.0 % | 0 s | 1202 | 0.00 | 0.00 | 0 s | 0.0 % |
| 2 amber | 1462 | 0.9 % | 0 s | 1483 | 1.42 | 3.73 | 1 s | 1.1 % |
| 3 coral | 1898 | 0.4 % | 0 s | 1898 | 0.00 | 0.00 | 0 s | 0.0 % |
| 4 pine | 6826 | 0.0 % | 0 s | 6826 | 0.00 | 0.00 | 0 s | 0.0 % |
| 5 forge | 28342 | 100.0 % | 66 s | 29628 | 4.34 | 16.04 | 62 s | 4.3 % |
| 6 grotto | 76729 | 100.0 % | 2.8 min | 84675 | 9.38 | 34.19 | 6.5 min | 9.3 % |
| 7 polar | 152216 | 100.0 % | 5.5 min | 180503 | 15.67 | 56.73 | 22.5 min | 15.1 % |
| 8 sanctum | 382377 | 100.0 % | 13.6 min | 591124 | 35.31 | 124.09 | 2.73 h | 32.4 % |

*(g) gated, free, steady hand*

| Zone | Thaws | Overdrive share | Saved per run | Attempts | Overheats per 100 | per hour | Lost per run | Share of farm time |
|---|---|---|---|---|---|---|---|---|
| 1 birch | 1914 | 0.0 % | 0 s | 1914 | 0.00 | 0.00 | 0 s | 0.0 % |
| 2 amber | 2373 | 0.3 % | 0 s | 2373 | 0.00 | 0.00 | 0 s | 0.0 % |
| 3 coral | 4686 | 0.0 % | 0 s | 4686 | 0.00 | 0.00 | 0 s | 0.0 % |
| 4 pine | 11792 | 0.0 % | 0 s | 11792 | 0.00 | 0.00 | 0 s | 0.0 % |
| 5 forge | 47430 | 98.4 % | 5.7 min | 47430 | 0.00 | 0.00 | 0 s | 0.0 % |
| 6 grotto | 109524 | 97.8 % | 12.9 min | 109524 | 0.00 | 0.00 | 0 s | 0.0 % |
| 7 polar | 244194 | 97.4 % | 28.2 min | 244194 | 0.00 | 0.00 | 0 s | 0.0 % |
| 8 sanctum | 634718 | 96.6 % | 72.1 min | 634718 | 0.00 | 0.00 | 0 s | 0.0 % |

Warm Forge thaws (free): 4.3 % of Forge thaws (the share plus the warm note's one chosen block). The Forge achievement `forge.overdrive` (a crack whose last layer burst in Overdrive) is done at the first Overdrive thaw: free median 61.9 min.

**Tool rows (R44, sink `Tool`).** Median time each level is bought (runs that bought it); a level bought after the next zone's unlock is marked.

| Level | Price | Price ÷ next unlock | Opens with | Zone unlocked (median) | Cooling | Overheat Limit | Runs (both) | After the next zone? |
|---|---|---|---|---|---|---|---|---|
| 1 | 840 | 3.0 % | amber | 5.2 min | 8.1 min | 8.8 min | 200/200 | no |
| 2 | 19.0K | 3.0 % | coral | 14.8 min | 18.1 min | 18.4 min | 200/200 | no |
| 3 | 690K | 3.0 % | pine | 30.3 min | 36.8 min | 37.5 min | 200/200 | no |
| 4 | 29.0M | 3.1 % | forge | 61.0 min | 73.3 min | 75.0 min | 200/200 | no |
| 5 | 1.2B | 3.0 % | grotto | 2.09 h | 2.38 h | 2.45 h | 200/200 | no |
| 6 | 36.0B | 3.0 % | polar | 4.12 h | 4.79 h | 4.96 h | 200/200 | no |
| 7 | 1.1T | 3.1 % | sanctum | 8.67 h | 9.12 h | 9.55 h | 200/200 | no |

Coins spent per sink (all runs pooled; median run: the Tool share of each run's own spending). Late heaters dominate the totals, so the share is also given per zone (Coins spent from that zone's unlock, the unlock included, to the next) and by play time.

| Profile | Tool share (pooled) | Median run | Zone | Heater | Slot | Boots | Net | Beam | Bestiary | Tool |
|---|---|---|---|---|---|---|---|---|---|---|
| Free, 20.00 h | **10.7 %** | 10.6 % | 5.8 % | 76.6 % | 0.2 % | 4.3 % | 2.3 % | 0.0 % | 0.0 % | 10.7 % |
| Free, first 14.00 h | **13.0 %** | 10.6 % | 7.1 % | 71.6 % | 0.3 % | 5.3 % | 2.8 % | 0.0 % | 0.0 % | 13.0 % |
| All passes, 14.00 h | **10.6 %** | 10.6 % | 5.8 % | 76.7 % | 0.2 % | 4.3 % | 2.3 % | 0.0 % | 0.0 % | 10.6 % |

| Tool share of the Coins spent | in 1 birch | in 2 amber | in 3 coral | in 4 pine | in 5 forge | in 6 grotto | in 7 polar | in 8 sanctum | by 1 h | by 4 h | by 8 h |
|---|---|---|---|---|---|---|---|---|---|---|---|
| Free (g) | 0.0 % | 4.4 % | 3.9 % | 4.1 % | 5.3 % | 6.6 % | 4.4 % | 11.2 % | 9.5 % | 12.0 % | 14.1 % |
| All passes (g) | 0.0 % | 4.5 % | 2.8 % | 4.2 % | 6.3 % | 6.8 % | 5.1 % | 11.0 % | 11.5 % | 14.2 % | 12.6 % |

Tool levels bought after the next zone's unlock: none.

**Zone times with the rev 106 systems (free, medians; reported, the gate is (g)).**

| Milestone | Window | **(g) gated** | Rev 106 off (modes only) | Tool rows not bought | Normal only | Overdrive everywhere | Overdrive everywhere, rows not bought | steady hand | All passes (g) | All passes, Overdrive everywhere |
|---|---|---|---|---|---|---|---|---|---|---|
| first pet | 15 s–35 s | **30 s** | 30 s | 30 s | 30 s | 30 s | 30 s | 30 s | 26 s | 26 s |
| Heat Gun (heater 2) | 45 s–110 s | **69 s** | 69 s | 69 s | 69 s | 69 s | 69 s | 69 s | 41 s | 41 s |
| exhibit full (4 slots) | 30 s–4.0 min | **117 s** | 117 s | 117 s | 117 s | 117 s | 117 s | 117 s | 4.8 min | 4.8 min |
| zone 2 Amber Quarry | 4.0 min–6.0 min | **5.2 min** | 5.2 min | 5.2 min | 5.2 min | 5.2 min | 5.2 min | 5.2 min | 2.6 min | 2.6 min |
| zone 3 Coral Tide | 12.0 min–17.0 min | **14.8 min** | 14.3 min | 14.3 min | 14.8 min | 14.8 min | 14.3 min | 14.8 min | 8.4 min | 8.4 min |
| zone 4 Pine Gorge | 27.0 min–38.0 min | **30.3 min** | 28.7 min | 28.7 min | 30.3 min | 30.3 min | 28.7 min | 30.3 min | 16.7 min | 16.7 min |
| zone 5 Obsidian Forge | 55.0 min–80.0 min | **61.0 min** | 55.3 min | 55.3 min | 61.0 min | 61.0 min | 55.3 min | 61.0 min | 33.7 min | 33.7 min |
| zone 6 Mushroom Grotto | 108.0 min–2.60 h | **2.09 h** | 114.1 min | 2.58 h | 2.08 h | 2.08 h | 2.28 h | 2.04 h | 72.0 min | 71.9 min |
| zone 7 Polar Observatory | 3.60 h–5.00 h | **4.12 h** | 3.78 h | 11.47 h ✗ | 3.99 h | 4.27 h | 9.61 h ✗ | 4.02 h | 2.40 h | 2.51 h |
| zone 8 Sanctuary | 7.00 h–9.50 h | **8.67 h** | 8.04 h | never ✗ | 8.30 h | 9.19 h | never ✗ | 8.23 h | 4.79 h | 5.09 h |

Same seeds in every column. Rev 106 off: the modes (Overdrive on Small and Medium from the Forge) without overheats or tool rows. Normal only and Overdrive everywhere keep the overheats and rows. ✗ = a free median outside its window (reported, not gated).

### Field Notes (R28)

Minutes from joining and from the note's zone unlock (median over runs; a run that never finishes it within 20.00 h counts as later than all). Limit: 1.5 × the zone's time-in-zone target, from its unlock; a note over it fails `--check` (coordinator 2026-12-04). Reward: 2 % of the next zone's unlock price (the Sanctuary: its own × 30), 2 significant digits.

| Note | Modelled | From join | From zone unlock | Limit | Runs done | Over the limit |
|---|---|---|---|---|---|---|
| birch: catch 5 pets in Birch | yes | 117 s | 117 s | 7.5 min | 196/200 | no |
| birch: thaw a Medium block | yes | 96 s | 96 s | 7.5 min | 200/200 | no |
| birch: catch a pet with Spark B or better | yes | 30 s | 30 s | 7.5 min | 200/200 | no |
| amber: catch a digging pet | no (species (Dig twist)) | | | | | |
| amber: thaw a Large block in Amber | yes | 11.4 min | 6.6 min | 14.3 min | 194/200 | no |
| amber: evolve a pet to ★2 | no (evolution is not modelled) | | | | | |
| coral: crack a shell block | yes | 18.4 min | 4.3 min | 27.1 min | 198/200 | no |
| coral: catch a pet that vanishes | no (species (Phantom archetype)) | | | | | |
| coral: thaw a Large block in Coral | yes | 24.2 min | 9.0 min | 27.1 min | 197/200 | no |
| coral: catch 3 Rare-or-better pets in Coral | yes | 20.9 min | 5.5 min | 27.1 min | 197/200 | no |
| pine: catch a night species | no (species (night only)) | | | | | |
| pine: thaw a Large block in Pine | yes | 47.0 min | 17.6 min | 51.4 min | 200/200 | no |
| pine: catch a pet with Spark A or better | yes | 31.7 min | 32 s | 51.4 min | 200/200 | no |
| pine: catch 25 pets in Pine | yes | 47.9 min | 16.5 min | 51.4 min | 182/200 | no |
| forge: burst a layer in Overdrive | yes | 61.9 min | 26 s | 97.7 min | 200/200 | no |
| forge: thaw a warm block | yes | 66.2 min | 54 s | 97.7 min | 198/200 | no |
| forge: thaw a Large block in Forge | yes | 92.5 min | 33.6 min | 97.7 min | 200/200 | no |
| forge: catch an Epic-or-better pet in Forge | yes | 96.0 min | 34.8 min | 97.7 min | 193/200 | no |
| forge: catch 40 pets in Forge | yes | 82.6 min | 22.7 min | 97.7 min | 197/200 | no |
| grotto: thaw a Large block in Grotto | yes | 3.00 h | 59.5 min | 3.10 h | 200/200 | no |
| grotto: catch 2 Epic-or-better pets in Grotto | yes | 3.07 h | 61.4 min | 3.10 h | 198/200 | no |
| grotto: catch a Frost, Golden or Crystal pet in Grotto | yes | 2.10 h | 20 s | 3.10 h | 200/200 | no |
| grotto: catch 50 pets in Grotto | yes | 2.39 h | 18.9 min | 3.10 h | 200/200 | no |
| grotto: evolve a pet to ★3 | no (evolution is not modelled) | | | | | |
| polar: catch a sliding pet | no (species (Slide twist)) | | | | | |
| polar: catch a pet on slick ice | no (where the chase ends (slick ice)) | | | | | |
| polar: thaw a Large block in Polar | yes | 6.49 h | 2.40 h | 5.88 h | 200/200 | no |
| polar: catch 3 Epic-or-better pets in Polar | yes | 6.16 h | 2.03 h | 5.88 h | 200/200 | no |
| polar: catch a pet at night in Polar | yes | 4.21 h | 5.2 min | 5.88 h | 200/200 | no |
| polar: catch 60 pets in Polar | yes | 4.65 h | 34.8 min | 5.88 h | 200/200 | no |
| sanctum: thaw a rite block | yes | 12.73 h | 4.02 h | 11.17 h | 199/200 | no |
| sanctum: catch a Legendary-or-better pet in the Sanctuary | yes | 17.44 h | 8.88 h | 11.17 h | 132/200 | no |
| sanctum: catch a pet with Spark S or better | yes | 8.86 h | 3.4 min | 11.17 h | 200/200 | no |
| sanctum: thaw 5 Large blocks in the Sanctuary | yes | 12.81 h | 4.14 h | 11.17 h | 199/200 | no |
| sanctum: catch 80 pets in the Sanctuary | yes | 9.17 h | 30.5 min | 11.17 h | 200/200 | no |
| sanctum: light a Sun Gate ray | no (species (all of a biome: 15, the Grotto 16 since rev 145)) | | | | | |

Notes over their limit: none.

Coins from notes per zone (median run, paid while in that zone): birch 60, amber 560, coral 39.0K, pine 1.4M, forge 95.0M, grotto 3.2B, polar 96.0B, sanctum 3.6T.

### Achievements (R28, rev 111)

Income Rush grants (x2 exhibit income, boosts.incomeUntil; Full Gallery at 10 pets on show, Pack Leader at the 5th follow slot (spec rev 168: Week of Thaws went with the daily reward); rev 151: each zone's found12, Deep Research and the 140-found milestone, which gave Embers), median time in (g): gen.gallery 10 min at 78.0 min (200/200 runs); gen.pack 15 min at 5.15 h (200/200 runs); birch.found12 10 min at never (0/200 runs); amber.found12 10 min at never (0/200 runs); coral.found12 10 min at never (5/200 runs); pine.found12 10 min at never (34/200 runs); forge.found12 10 min at never (3/200 runs); grotto.found12 10 min at never (70/200 runs); polar.found12 10 min at never (0/200 runs); sanctum.found12 10 min at never (35/200 runs); gen.research 15 min at 119.2 min (200/200 runs); found140 15 min at never (0/200 runs).

| Zone | Achievement Coins (catalogue, unchanged from the Field Notes) | Income Rush extra Coins (median run, accrued in that zone) |
|---|---|---|
| birch | 60 | 0 |
| amber | 1.7K | 0 |
| coral | 52.0K | 0 |
| pine | 1.8M | 0 |
| forge | 95.0M | 512M |
| grotto | 4.0B | 2.5B |
| polar | 144B | 79.4B |
| sanctum | 4.3T | 0 |

## Pet meta (ECO-03, spec rev 55 R35–R38, rev 60 R40)

Catalogues read from the Luau config (no copied tables): 155 species (74 Epic or rarer = 55 talents + 19 skill species), 25 huddles (`Config/Pets`, `Config/Talents`, `Config/Abilities`, `server/PetMeta/Huddles`). Numbers from EconomyData `talents`, `huddles`, `skills`, `rare`, `follow`.

**Model (rev 55 on).**

- *Species:* a prize's species is drawn as IceLogic.rollClass does: the class's tier weights restricted to the zone's mix and to tiers the zone has species of, the rolled tier moved to the nearest tier with a species the class may hold (`minBlock`; the more common on a tie), the species equally likely inside it. Its own random stream, so class, rarity roll, size, variant and Spark use the same stream as the rev 55 off columns. No species has spawn conditions in the config.
- *Rare rest (R35):* per zone on the 30-prize field: resting Legendary-or-rarer tiers weigh 0 and fitTier skips them; a Legendary-or-rarer spawn starts the shared rest (30–60 min) and its own tier's rest (Mythic 60–120, Celestial 120–240, Transcendent 240–480, Divine 360–720 min). Clocks start resting (shared 0–30 min, each tier 0 to its minimum), and a zone's first fill holds no Legendary-or-rarer block.
- *Talents (R36):* step × rarity units × star factor (every modelled pet is ★1), counted once per species on show; per kind talents and active huddles add up and are capped (Income +100 %, Thaw +60 %, Catch +60 %, Coins +150 %, Collector +60 min). Income multiplies exhibit income and Catch Coins multiplies catch rewards, both after the coin multiplier (the ×6 cap); Collector raises the 60 min cap (to at most 120 min); Catch speed divides the ring time; Thaw speed divides the R14 work by (1 + thaw), which is the same thaw time as rev 69's narrower trace lines (no ×40 cap applies to it).
- *Show best (R36, ExhibitAuto):* on every pen visit: keep every pet on show whose talent counts; Income talents, largest first, replace the lowest-income pet on show that is not kept while steady income rises (stop at the first that does not); fill the rest by income. Then the modelled player places Thaw and Catch talents with Base when the throughput estimate beats the income of the weakest earner they displace. *Throughput estimate (assumption):* Coins per second from catches only, a time average over about the last 30 min of play (walking included), scaled by how much the bonus shortens the block cycle (thaw and ring smoothed over the last blocks); finding better pets sooner is not valued, so it is conservative.
- *Followers (R38, R40, rev 60):* the first caught pet follows (rev 63). Follow slots 2–5 cost 3.0K, 75.0K, 50.0M, 50.0B and open with amber, coral, forge, polar; each is bought once its zone is unlocked under the exhibit slot rule (a minor purchase, trip allowed, the same saving rule). Skills fill the slots in the order Magnet, Hearth, Sure-foot, Wide net, Steady, Keen nose, one pet per skill (the strongest), each only when its estimated gain beats what it costs on show; a complete huddle follows when its value beats its cost and the skills it displaces, best net first (rev 118: an Income huddle's value is its bonus on the exhibit income left once its members follow, the baseline of its cost; before, two Income huddles swapped places on every pen visit). *Cost (assumption):* the exhibit income the set of followers takes away (the best `slots` incomes of all other pets with and without the set, every member priced together, the cheapest copy of each species) plus a counting talent it removes. The first pet keeps following until the plan needs its slot. A follower is never on show. Followers are re-planned on each pen visit and when a new species is found.
- *Skills:* Magnet pays the collector into the wallet every 12 ÷ s min (at least 3 min) wherever the player is, and the player then presses Show best from the Pets panel (assumption). Hearth (owner only, solo) divides the thaw work by (1 + 0.03 × s). Sure-foot multiplies walk speed (+3 % × s, cap 12 %). *Wide net (assumption):* half of its radius gain becomes ring time (ring ÷ (1 + 0.5 × radius gain)). *Steady (assumption):* the owner loses the net for one 2 s gap per 10 s of ring; outside the net the ring drains 10 %/s after a 1 s grace, Steady drains × its factor after its grace. *Keen nose:* the player takes the rarest thawable block of the zone (then the best score); the model already sees all 30 prizes, so it only changes the choice towards rarity.
- *Crowds (AC2):* free players joining at random times in the server's first 2 h, each playing 8 h of active time; they share each zone's 30 prizes (a taken block is skipped until it cracks, then its slot rerolls) and its rest clocks, and the player whose clock is earliest moves next (first come). Simplifications: one block cycle with its walks and trips is one move; no co-thaw help, no Hearth on others, no Keen nose marks for others.

### Zone times: rev 55 off and on, follow slot purchases off and on (free, medians)

| Milestone | Window | Rev 55 off (e) | **Rev 55 on (g)** | Rev 55 on, follow slots not bought | Rev 55 on, player takes off stale talents (variant) |
|---|---|---|---|---|---|
| zone 2 Amber Quarry | 4.0 min–6.0 min | 5.0 min | **5.2 min** | 5.2 min | 5.2 min |
| zone 3 Coral Tide | 12.0 min–17.0 min | 14.4 min | **14.8 min** | 14.8 min | 14.8 min |
| zone 4 Pine Gorge | 27.0 min–38.0 min | 29.1 min | **30.3 min** | 29.3 min | 30.2 min |
| zone 5 Obsidian Forge | 55.0 min–80.0 min | 59.6 min | **61.0 min** | 59.6 min | 60.0 min |
| zone 6 Mushroom Grotto | 108.0 min–2.60 h | 2.09 h | **2.09 h** | 2.03 h | 2.09 h |
| zone 7 Polar Observatory | 3.60 h–5.00 h | 4.58 h | **4.12 h** | 4.15 h | 4.12 h |
| zone 8 Sanctuary | 7.00 h–9.50 h | 9.25 h | **8.67 h** | 8.94 h | 8.38 h |
| firstEpic | – | 12.3 min | **12.9 min** | 12.9 min | 12.9 min |
| firstLegendary | – | 5.48 h | **8.49 h** | 7.59 h | 8.01 h |

Same seeds in every column. (e) predates rev 106 (no overheats, no tool rows); the other columns have them. The last column is a report variant, not the spec: before Show best the player takes off a counting talent pet whose estimated gain is below the income of the best pet it keeps off show (R36 Show best keeps every counting talent forever, see the stale slots below).

### Follow slots (rev 60)

| Slot | Price | Opens with | Zone unlocked (median) | Bought (median) | P90 | Runs that bought it | After the next zone's unlock? |
|---|---|---|---|---|---|---|---|
| 2 | 3.0K | amber | 5.2 min | 12.1 min | 14.5 min | 200/200 | no |
| 3 | 75.0K | coral | 14.8 min | 24.9 min | 29.2 min | 200/200 | no |
| 4 | 50.0M | forge | 61.0 min | 80.9 min | 95.8 min | 200/200 | no |
| 5 | 50.0B | polar | 4.12 h | 5.15 h | 6.44 h | 200/200 | no |

Follow slots bought after the next zone's unlock (the player left the slot's zone without it): none.

Runs that ever followed a skill (of 200, 20.00 h): Magnet 42, Hearth 135, Sure-foot 172, Wide net 0, Steady 135, Keen nose 60. Huddles ever active: Burrow Buddies (Heat, 3 units) 1, Dig Crew (Catch Coins, 3 units) 55, Tide Pool (Overheat limit, 5 units) 4, Night Shift (Catch speed, 5 units) 66, Masked Bandits (Income, 5 units) 193, Hearth Kin (Heat, 7 units) 6, Mushroom Ring (Collector, 5 units) 3, Temple Keepers (Income, 7 units) 150, Quarry Lookouts (Heat, 3 units) 5, Warm Currents (Heat, 5 units) 17. Species found by 20.00 h: median 72 of 155.

### Talents and huddles at each checkpoint (free, medians)

| Time | Income bonus | Its share of steady income | Thaw | Catch | Coins | Collector | Heat (pets) | Heat bonus (with research, rev 90) | Active huddles | Followers | Pets on show kept for a counting talent | Their share of exhibit income |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 45 s | +0.0 % | 0.0 % | +0.0 % | +0.0 % | +0.0 % | +0 min | +0.0 % | +0.0 % | 0 | 1 | 0 of 4 | 0.0 % |
| 60 s | +0.0 % | 0.0 % | +0.0 % | +0.0 % | +0.0 % | +0 min | +0.0 % | +0.0 % | 0 | 1 | 0 of 4 | 0.0 % |
| 3.0 min | +0.0 % | 0.0 % | +0.0 % | +0.0 % | +0.0 % | +0 min | +0.0 % | +0.0 % | 0 | 1 | 0 of 4 | 0.0 % |
| 5.0 min | +0.0 % | 0.0 % | +0.0 % | +0.0 % | +0.0 % | +0 min | +0.0 % | +0.0 % | 0 | 1 | 0 of 4 | 0.0 % |
| 10.0 min | +0.0 % | 0.0 % | +0.0 % | +0.0 % | +0.0 % | +0 min | +0.0 % | +5.0 % | 0 | 1 | 0 of 5 | 0.0 % |
| 30.0 min | +0.0 % | 0.0 % | +0.0 % | +5.0 % | +0.0 % | +0 min | +0.0 % | +10.0 % | 0 | 1 | 1 of 7 | 5.5 % |
| 60.0 min | +25.0 % | 20.0 % | +0.0 % | +5.0 % | +0.0 % | +0 min | +0.0 % | +15.0 % | 1 | 2 | 1 of 9 | 17.3 % |
| 4.00 h | +0.0 % | 0.0 % | +0.0 % | +10.0 % | +0.0 % | +5 min | +0.0 % | +20.0 % | 1 | 3 | 4 of 10 | 52.9 % |
| 8.00 h | +0.0 % | 0.0 % | +0.0 % | +10.0 % | +0.0 % | +5 min | +5.0 % | +25.0 % | 1 | 4 | 5 of 10 | 8.1 % |

Stale slots at 8 h: Show best step 1 keeps every pet whose talent counts, so a talent pet put on show in an early zone (by the income fill or by Base) stays there for good. Median pets on show at 8 h that are kept and earn under 1 % of the best pet on show: **1** (P90 3) of 10 slots.

### Worth a slot (AC3, G5)

A Legendary ★1 pet (normal, Spark ×1) with each kind's talent swapped in. *Weakest pet on show* (the AC wording) may be a kept talent pet, whose own talent is then lost too; *weakest earner* is the lowest-income pet on show that is not kept (Show best step 3). Gain: Income = the steady income change before the slot's cost; Thaw, Catch, Coins, Collector = the throughput estimate (Coins/s from catches). Cost: the income and talent the swap gives up. Medians over the runs with a full exhibit.

| Time | Pet | Swapped for | Income | Thaw speed | Catch speed | Catch Coins | Collector | Heat | Slot cost |
|---|---|---|---|---|---|---|---|---|---|
| 60.0 min | Birch Legendary | weakest pet on show | 5.5K (net +4.5K) | 32 (net −1.0K) | 26 (net −968) | 162 (net −560) | 0 (net −1.1K) | 0 (net −1.1K) | +1.1K |
| 60.0 min | Birch Legendary | weakest earner | 5.5K (net +1.6K) | 32 (net −1.1K) | 26 (net −1.1K) | 162 (net −996) | 0 (net −1.1K) | 0 (net −1.1K) | +1.1K |
| 60.0 min | farm-zone Legendary | weakest pet on show | 18.5K (net +174K) | 32 (net +156K) | 26 (net +156K) | 162 (net +156K) | 0 (net +156K) | 0 (net +156K) | −156K |
| 4.00 h | Birch Legendary | weakest pet on show | 1.3M (net +1.3M) | 4.9K (net +2.6K) | 6.5K (net +4.1K) | 34.0K (net +30.5K) | 0 (net −1.2K) | 0 (net −1.2K) | +1.2K |
| 4.00 h | Birch Legendary | weakest earner | 1.3M (net +802K) | 4.9K (net −258K) | 6.5K (net −257K) | 34.0K (net −233K) | 0 (net −263K) | 0 (net −263K) | +263K |
| 4.00 h | farm-zone Legendary | weakest pet on show | 2.6M (net +16.7M) | 4.9K (net +14.3M) | 6.5K (net +14.3M) | 34.0K (net +14.4M) | 0 (net +14.3M) | 0 (net +14.3M) | −14.3M |
| 8.00 h | Birch Legendary | weakest pet on show | 20.7M (net +20.3M) | 45.4K (net +21.0K) | 61.5K (net +36.9K) | 332K (net +295K) | 2.7K (net −25.7K) | 0 (net −30.5K) | +30.2K |
| 8.00 h | Birch Legendary | weakest earner | 17.5M (net −12.5M) | 45.4K (net −38.1M) | 61.2K (net −38.0M) | 332K (net −37.1M) | 2.6K (net −38.2M) | 0 (net −38.2M) | +38.2M |
| 8.00 h | farm-zone Legendary | weakest pet on show | 32.7M (net +152M) | 45.4K (net +115M) | 61.5K (net +115M) | 332K (net +115M) | 2.7K (net +115M) | 0 (net +115M) | −115M |

**G5:** at 8 h the Birch Legendary ★1 Income talent (+10 %) for the weakest pet on show changes steady income by **+20.3M/s** (median; 200/200 runs rise) — OK. For the weakest earner that is not kept: −12.5M/s (-5.9 % of the median income), reported.

Kinds whose Birch Legendary talent does not earn its slot at 8 h: against the weakest pet on show: Collector, Heat; against the weakest earner: Income, Thaw speed, Catch speed, Catch Coins, Collector, Heat.

### Magnet and Keen nose (free)

Magnet followed in 42/200 runs (there: median 19.37 h with Magnet following and 96 payouts per run, 20.00 h runs). Walking to and from the pen saved against the same seed with Magnet's effect off (paired): median **31.3 min** per run (P90 37.2 min), 17 pen trips, 98 s per hour of Magnet. The runs diverge once Magnet follows, so the pair also carries what the player did differently afterwards.

Keen nose followed in 60/200 runs. What it adds there (same seed, Keen nose's choice off): Legendary-or-rarer catches per run 2 with, 1 without (medians); zone 8 at 8.26 h with, 8.98 h without. The model already sees all 30 prizes, so Keen nose only turns the choice towards rarity; its marking value to a player who does not see every block is not modelled.

### Legendary-or-rarer catches per hour of play in each zone

Catches of Legendary or rarer per hour spent thawing and catching in that zone (all runs pooled). Solo: the free profile alone on its server (20.00 h). Rev 55 off rolls the tier only (no fitTier, no rests).

| Run | birch | amber | coral | pine | forge | grotto | polar | sanctum |
|---|---|---|---|---|---|---|---|---|
| Solo, rev 55 off | 0.50 | 0.54 | 0.19 | 0.20 | 0.09 | 0.04 | 0.08 | 0.06 |
| Solo, rev 55 on | 0.00 | 0.00 | 0.00 | 0.15 | 0.03 | 0.08 | 0.07 | 0.10 |
| Crowd of 1 | 0.09 | 0.00 | 0.00 | 0.17 | 0.03 | 0.07 | 0.06 | 0.00 |
| Crowd of 8 | 0.05 | 0.00 | 0.00 | 0.14 | 0.04 | 0.12 | 0.06 | 0.00 |
| Crowd of 16 | 0.03 | 0.01 | 0.00 | 0.16 | 0.04 | 0.10 | 0.06 | 0.00 |
| Crowd of 20 | 0.05 | 0.01 | 0.00 | 0.13 | 0.03 | 0.09 | 0.05 | 0.00 |

### Crowds (AC2): active time to the first Legendary-or-rarer catch

200 servers per crowd; every player plays 8.00 h of active time from its join (joins uniform in the first 2 h). No gate (rev 56: no bad-luck protection). MaxPlayers is 16 (spec rev 112); 20 is a stress case. Zone block slots are not crowded here (every slot rerolls at once and nobody walks between blocks): the per-player block rate in a crowded zone is in tools/sim/crowd_sim.mjs.

| Players | Player runs | Median | P90 | Players with one within 8 h |
|---|---|---|---|---|
| 1 | 200 | never | never | 74 (37.0 %) |
| 8 | 1600 | never | never | 639 (39.9 %) |
| 16 | 3200 | never | never | 743 (23.2 %) |
| 20 | 4000 | never | never | 745 (18.6 %) |

### G4: balances with the income factor at ×24

Income factor x24 stress (G4): coin multiplier ×6 with Income Rush ×2 on exhibits only, Income bonus held at its +100 % cap, all-pass thaw and slots, 200 runs of 14.00 h. Highest wallet **5.42e15**, highest collector **1.46e15** (free 2.07e13, all passes 9.42e13); limit: the wallet clamp 9.01e15 (2^53 − 1, below the 1e18 Coins cap). A run that has bought everything stops; if that player kept playing to 14.00 h at its last income and catch rate, the highest wallet would be **4.90e15** — OK. Zone 8 at 94.6 min, the last heater at 13.37 h (medians); the model stops buying when everything is bought.

## All passes (Double Coins, Double Heat, Twin Beam, Exhibit +3, VIP), rev 51 prices, rev 55 on (200 runs)

| Milestone | Median | P90 | Window |
|---|---|---|---|
| first pet | 26 s | 28 s | 15 s–35 s OK |
| exhibit full (4 slots) | 4.8 min | 6.1 min | 30 s–4.0 min MISS |
| Heat Gun (heater 2) | 41 s | 44 s | 45 s–110 s MISS |
| firstRare | 41 s | 59 s |  |
| firstEpic | 11.2 min | 50.9 min |  |
| slotBought | 5.9 min | 7.5 min |  |
| heater3 | 3.2 min | 3.3 min |  |
| zone 2 Amber Quarry | 2.6 min | 2.7 min | 4.0 min–6.0 min MISS |
| firstLegendary | 4.46 h | 11.43 h |  |
| heater4 | 5.1 min | 5.7 min |  |
| zone 3 Coral Tide | 8.4 min | 10.4 min | 12.0 min–17.0 min MISS |
| heater5 | 12.2 min | 14.4 min |  |
| zone 4 Pine Gorge | 16.7 min | 19.0 min | 27.0 min–38.0 min MISS |
| heater6 | 25.8 min | 29.8 min |  |
| zone 5 Obsidian Forge | 33.7 min | 39.2 min | 55.0 min–80.0 min MISS |
| heater7 | 54.7 min | 62.5 min |  |
| zone 6 Mushroom Grotto | 72.0 min | 83.4 min | 108.0 min–2.60 h MISS |
| heater8 | 94.3 min | 111.5 min |  |
| zone 7 Polar Observatory | 2.40 h | 2.90 h | 3.60 h–5.00 h MISS |
| heater9 | 3.52 h | 4.45 h |  |
| zone 8 Sanctuary | 4.79 h | 5.82 h | 7.00 h–9.50 h MISS |
| heater10 | 7.16 h | 8.33 h |  |
| heater11 | never | never |  |
| heater12 | never | never |  |

| Time | Income/s (median) | In collector | Zone | Heater | Pets caught |
|---|---|---|---|---|---|
| 45 s | 6 | 0 | 1 | 2 | 2 |
| 60 s | 10 | 82 | 1 | 2 | 3 |
| 3.0 min | 25 | 864 | 2 | 2 | 6 |
| 5.0 min | 165 | 3.8K | 2 | 3 | 9 |
| 10.0 min | 443 | 41.0K | 3 | 4 | 14 |
| 30.0 min | 63.5K | 4.9M | 4 | 6 | 44 |
| 60.0 min | 677K | 288M | 5 | 7 | 138 |
| 4.00 h | 216M | 239B | 7 | 9 | 973 |
| 8.00 h | 4.8B | 6.8T | 8 | 10 | 1949 |

Peak wallet within 14.00 h: median 2.44e14, max 5.98e14; runs above 1.00e15: 0/200; wallet clamp 9.01e15 never reached.

### All passes vs free (medians)

| Milestone | Free | All passes | All passes / free |
|---|---|---|---|
| Heat Gun (heater 2) | 69 s | 41 s | 0.60 |
| zone 2 Amber Quarry | 5.2 min | 2.6 min | 0.50 |
| zone 3 Coral Tide | 14.8 min | 8.4 min | 0.57 |
| zone 4 Pine Gorge | 30.3 min | 16.7 min | 0.55 |
| zone 5 Obsidian Forge | 61.0 min | 33.7 min | 0.55 |
| zone 6 Mushroom Grotto | 2.09 h | 72.0 min | 0.58 |
| zone 7 Polar Observatory | 4.12 h | 2.40 h | 0.58 |
| zone 8 Sanctuary | 8.67 h | 4.79 h | 0.55 |

The §3 assumption is about half the free time; the rev 11 owner question (cap the pass speed-up at 1.5×) is still open.

### Longest wait between two purchases or unlocks (all passes)

A wait runs from one purchase or unlock (heater, Beam, Speed, Net, slot, zone; joining counts as the first) to the next and belongs to the zone the player is in when it starts. Per run the longest wait in each zone; median and P90 over the runs.

| Zone | Median | P90 | Limit (§3, assumption) | Most often ends with | Over the limit |
|---|---|---|---|---|---|
| 1 birch | 67 s | 73 s | 2.0 min | zone 2 unlock (98 %) | no |
| 2 amber | 93 s | 115 s | 2.0 min | zone 3 unlock (95 %) | no |
| 3 coral | 2.1 min | 3.1 min | 5.0 min | zone 4 unlock (89 %) | no |
| 4 pine | 4.5 min | 6.4 min | 5.0 min | zone 5 unlock (82 %) | no |
| 5 forge | 10.0 min | 16.9 min | 10.0 min | zone 6 unlock (54 %) | **YES** |
| 6 grotto | 27.3 min | 39.6 min | 10.0 min | zone 7 unlock (38 %) | **YES** |
| 7 polar | 46.5 min | 54.1 min | 15.0 min | Net level (50 %) | **YES** |
| 8 sanctum | 106.2 min | 2.73 h | 15.0 min | Solar Forge (100 %) | **YES** |

## Heat (spec rev 90, R18)

Heat = floor(heater heat × (1 + bonus)); bonus = min(100 %, Heat talents and huddles (pets, at most 80 %) + 5 % per Bestiary research level). A block needs zone heat × its class need (small 1, medium 1.5, large 5, titan 15, core 50) and thaws in its class time at zone heat × its class heat (small 1, medium 3, large 10, titan 25, core 50).

| Zone | Class | Needs (Heat) | Heater without bonus | Heater at the cap | Rev 89 heater |
|---|---|---|---|---|---|
| 1 birch | small | 10 | 1 Pocket Heater | 1 Pocket Heater | 1 Pocket Heater |
| 1 birch | medium | 15 | 2 Heat Gun | 1 Pocket Heater | 2 Heat Gun |
| 1 birch | large | 50 | 3 Thermal Blaster | 2 Heat Gun | 3 Thermal Blaster |
| 2 amber | small | 30 | 2 Heat Gun | 2 Heat Gun | 2 Heat Gun |
| 2 amber | medium | 45 | 3 Thermal Blaster | 2 Heat Gun | 3 Thermal Blaster |
| 2 amber | large | 150 | 4 Flame Lance | 3 Thermal Blaster | 4 Flame Lance |
| 2 amber | titan | 450 | 5 Magma Cannon | 4 Flame Lance | 5 Magma Cannon |
| 2 amber | core | 1.5K | 6 Plasma Reactor | 5 Magma Cannon | 6 Plasma Reactor |
| 3 coral | small | 100 | 3 Thermal Blaster | 3 Thermal Blaster | 3 Thermal Blaster |
| 3 coral | medium | 150 | 4 Flame Lance | 3 Thermal Blaster | 4 Flame Lance |
| 3 coral | large | 500 | 5 Magma Cannon | 4 Flame Lance | 5 Magma Cannon |
| 3 coral | titan | 1.5K | 6 Plasma Reactor | 5 Magma Cannon | 6 Plasma Reactor |
| 3 coral | core | 5.0K | 7 Star Furnace | 6 Plasma Reactor | 7 Star Furnace |
| 4 pine | small | 300 | 4 Flame Lance | 4 Flame Lance | 4 Flame Lance |
| 4 pine | medium | 450 | 5 Magma Cannon | 4 Flame Lance | 5 Magma Cannon |
| 4 pine | large | 1.5K | 6 Plasma Reactor | 5 Magma Cannon | 6 Plasma Reactor |
| 4 pine | titan | 4.5K | 7 Star Furnace | 6 Plasma Reactor | 7 Star Furnace |
| 4 pine | core | 15.0K | 8 Comet Torch | 7 Star Furnace | 8 Comet Torch |
| 5 forge | small | 1.0K | 5 Magma Cannon | 5 Magma Cannon | 5 Magma Cannon |
| 5 forge | medium | 1.5K | 6 Plasma Reactor | 5 Magma Cannon | 6 Plasma Reactor |
| 5 forge | large | 5.0K | 7 Star Furnace | 6 Plasma Reactor | 7 Star Furnace |
| 5 forge | titan | 15.0K | 8 Comet Torch | 7 Star Furnace | 8 Comet Torch |
| 5 forge | core | 50.0K | 9 Nova Lance | 8 Comet Torch | 9 Nova Lance |
| 6 grotto | small | 3.0K | 6 Plasma Reactor | 6 Plasma Reactor | 6 Plasma Reactor |
| 6 grotto | medium | 4.5K | 7 Star Furnace | 6 Plasma Reactor | 7 Star Furnace |
| 6 grotto | large | 15.0K | 8 Comet Torch | 7 Star Furnace | 8 Comet Torch |
| 6 grotto | titan | 45.0K | 9 Nova Lance | 8 Comet Torch | 9 Nova Lance |
| 6 grotto | core | 150K | 10 Solar Forge | 9 Nova Lance | 10 Solar Forge |
| 7 polar | small | 10.0K | 7 Star Furnace | 7 Star Furnace | 7 Star Furnace |
| 7 polar | medium | 15.0K | 8 Comet Torch | 7 Star Furnace | 8 Comet Torch |
| 7 polar | large | 50.0K | 9 Nova Lance | 8 Comet Torch | 9 Nova Lance |
| 7 polar | titan | 150K | 10 Solar Forge | 9 Nova Lance | 10 Solar Forge |
| 7 polar | core | 500K | 11 Aurora Engine | 10 Solar Forge | 11 Aurora Engine |
| 8 sanctum | small | 30.0K | 8 Comet Torch | 8 Comet Torch | 8 Comet Torch |
| 8 sanctum | medium | 45.0K | 9 Nova Lance | 8 Comet Torch | 9 Nova Lance |
| 8 sanctum | large | 150K | 10 Solar Forge | 9 Nova Lance | 10 Solar Forge |
| 8 sanctum | titan | 450K | 11 Aurora Engine | 10 Solar Forge | 11 Aurora Engine |
| 8 sanctum | core | 1.5M | 12 Divine Sun | 11 Aurora Engine | 12 Divine Sun |

**G6 (heater kept):** OK: at the 100 % cap no zone opens without its own heater (heater k-1 × 2 stays under zone k's Small need) and no class opens more than one heater early; without a bonus every class needs its rev 89 heater; 200 free runs: 0 catches in a zone without its heater, 0.0 % of catches were of a class the bonus opened early.

### When each class opens (free, median time thawable in an unlocked zone)

Rev 90 (this build) and the rev 89 rules (heater heat only, need = class heat, no research bought) on the same seeds and data. `never`: not within the horizon in most runs.

| Zone | small | medium | large | titan | core |
|---|---|---|---|---|---|
| 1 birch | 0 s (rev 89 0 s) | 69 s (rev 89 69 s) | 2.9 min (rev 89 2.9 min) | - | - |
| 2 amber | 5.2 min (rev 89 5.2 min) | 5.2 min (rev 89 5.2 min) | 9.8 min (rev 89 10.1 min) | 22.7 min (rev 89 22.4 min) | 45.7 min (rev 89 46.1 min) |
| 3 coral | 14.8 min (rev 89 14.8 min) | 14.8 min (rev 89 14.8 min) | 22.7 min (rev 89 22.4 min) | 45.7 min (rev 89 46.1 min) | 91.3 min (rev 89 96.8 min) |
| 4 pine | 30.3 min (rev 89 30.2 min) | 30.3 min (rev 89 30.2 min) | 45.7 min (rev 89 46.1 min) | 90.3 min (rev 89 96.8 min) | 2.98 h (rev 89 3.13 h) |
| 5 forge | 61.0 min (rev 89 59.7 min) | 61.0 min (rev 89 59.7 min) | 91.3 min (rev 89 96.8 min) | 2.98 h (rev 89 3.13 h) | 6.47 h (rev 89 6.94 h) |
| 6 grotto | 2.09 h (rev 89 2.14 h) | 2.09 h (rev 89 2.14 h) | 2.98 h (rev 89 3.13 h) | 6.47 h (rev 89 6.94 h) | 12.71 h (rev 89 13.31 h) |
| 7 polar | 4.12 h (rev 89 4.29 h) | 4.12 h (rev 89 4.29 h) | 6.47 h (rev 89 6.94 h) | 12.71 h (rev 89 13.31 h) | never (rev 89 never) |
| 8 sanctum | 8.67 h (rev 89 9.19 h) | 8.67 h (rev 89 9.19 h) | 12.71 h (rev 89 13.31 h) | never (rev 89 never) | never (rev 89 never) |

Research bought (free, median): L1 7.2 min, L2 21.9 min, L3 46.8 min, L4 119.2 min. Heat bonus at 20 h (median): +25.0 %.

## Walking from pen 1 (ECO-01-AC3 route)

Free profile (the gate runs (g), 200 seeds). Boots at unlock = the median Speed level a run holds when the zone unlocks (zone 1: level 0, open from the start); Unlocked = runs that reached the zone. Walk speed 16 + 1 × level studs/s (max level 48: 64 studs/s); Sure-foot followers not counted. Gate (ECO-01-AC3, spec rev 100: the owner chose more Speed levels): every one-way trip to a zone entry at most 60 s at the median level and at max Speed.

| Zone | To its entry (studs) | To its middle (studs) | Unlocked | Boots at unlock (median) | One way to the entry at that level | to the entry at max Speed | One way to the middle at Speed 0 | at max Speed |
|---|---|---|---|---|---|---|---|---|
| 1 birch | 191 | 411 | 200/200 | 0 | 12 s | 3 s | 26 s | 6 s |
| 2 amber | 655 | 875 | 200/200 | 2 | 36 s | 10 s | 55 s | 14 s |
| 3 coral | 1119 | 1339 | 200/200 | 9 | 45 s | 17 s | 84 s | 21 s |
| 4 pine | 1583 | 1803 | 200/200 | 17 | 48 s | 25 s | 113 s | 28 s |
| 5 forge | 2047 | 2267 | 200/200 | 23 | 52 s | 32 s | 2.4 min | 35 s |
| 6 grotto | 2511 | 2731 | 200/200 | 30 | 55 s | 39 s | 2.8 min | 43 s |
| 7 polar | 2975 | 3195 | 200/200 | 40 | 53 s | 46 s | 3.3 min | 50 s |
| 8 sanctum | 3439 | 3659 | 200/200 | 47 | 55 s | 54 s | 3.8 min | 57 s |

One-way trips to a zone entry over 60 s (gate, spec rev 100): none.

## Comets (spec rev 110, SOC-02)

A solo server's comets in the (g) model: one every 240–360 s from the last one's end, in a zone the player has unlocked, claimable 2.6 s after it starts falling for 180 s; its pet one tier up (never below Rare, the rare rests binding) and Starfall at 10 % (a look only, rev 122). The player takes a live comet after its current catch when it can thaw it: "farm zone" only in the zone it farms (the gate), "any zone" also walks to an older zone (informational). Same seeds as (g).

| Milestone | Window | (g) no comets | **comets, farm zone (gate)** | comets, any zone |
|---|---|---|---|---|
| first pet | 15 s–35 s | 30 s | **30 s OK** | 30 s |
| Heat Gun (heater 2) | 45 s–110 s | 69 s | **69 s OK** | 69 s |
| exhibit full (4 slots) | 30 s–4.0 min | 117 s | **117 s OK** | 117 s |
| zone 2 Amber Quarry | 4.0 min–6.0 min | 5.2 min | **5.2 min OK** | 5.2 min |
| zone 3 Coral Tide | 12.0 min–17.0 min | 14.8 min | **14.5 min OK** | 14.7 min |
| zone 4 Pine Gorge | 27.0 min–38.0 min | 30.3 min | **29.4 min OK** | 28.8 min |
| zone 5 Obsidian Forge | 55.0 min–80.0 min | 61.0 min | **57.7 min OK** | 58.8 min |
| zone 6 Mushroom Grotto | 108.0 min–2.60 h | 2.09 h | **2.06 h OK** | 2.12 h |
| zone 7 Polar Observatory | 3.60 h–5.00 h | 4.12 h | **4.10 h OK** | 4.30 h |
| zone 8 Sanctuary | 7.00 h–9.50 h | 8.67 h | **8.73 h OK** | 10.04 h ✗ |
| first Legendary-or-rarer catch | – | 8.49 h | **7.08 h** | 105.9 min |

Per hour of play (medians, farm zone): 7.6 comets land, 0.6 taken (0.3 % of catches), 0.05 Legendary or rarer, 0.05 Starfall. Any zone: 10.2 taken, 1.00 Starfall. A comet the player cannot thaw yet (R18) or that lands elsewhere fades unclaimed.

Gate (rev 110): with comets on (farm zone) every G1 window holds; it does. When a window moves, the comet cadence (Config/Comets EVERY) or the Starfall chance is tuned, never another system.

### Core Warmth (COR-02, R12 rev 147)

Core Warmth: ×1.2 melt for 300 s after each Core Ice reward (refreshed, never stacked), inside the ×40 cap. The hub clock: the first at 300 s, then every 900 s; an event is taken as 113 s. Upper bound: the player joins every one (Warmth on 33 % of the time) and the walk and the event cost no play time; "1 in 3" joins every third. Not gated (report).

| Milestone | Window | **(g) gated, free** | (g) + Warmth, every event | (g) + Warmth, 1 in 3 | All passes | All passes + Warmth, every event |
|---|---|---|---|---|---|---|
| first pet | 15 s–35 s | **30 s** | 30 s | 30 s | 26 s | 26 s |
| Heat Gun (heater 2) | 45 s–110 s | **69 s** | 69 s | 69 s | 41 s | 41 s |
| exhibit full (4 slots) | 30 s–4.0 min | **117 s** | 113 s | 115 s | 4.8 min | 4.8 min |
| zone 2 Amber Quarry | 4.0 min–6.0 min | **5.2 min** | 5.2 min | 5.2 min | 2.6 min | 2.6 min |
| zone 3 Coral Tide | 12.0 min–17.0 min | **14.8 min** | 14.7 min | 14.9 min | 8.4 min | 8.5 min |
| zone 4 Pine Gorge | 27.0 min–38.0 min | **30.3 min** | 30.8 min | 30.4 min | 16.7 min | 16.4 min |
| zone 5 Obsidian Forge | 55.0 min–80.0 min | **61.0 min** | 61.3 min | 60.4 min | 33.7 min | 33.7 min |
| zone 6 Mushroom Grotto | 108.0 min–2.60 h | **2.09 h** | 2.06 h | 2.05 h | 72.0 min | 70.4 min |
| zone 7 Polar Observatory | 3.60 h–5.00 h | **4.12 h** | 4.13 h | 4.15 h | 2.40 h | 2.36 h |
| zone 8 Sanctuary | 7.00 h–9.50 h | **8.67 h** | 8.55 h | 8.56 h | 4.79 h | 4.64 h |

Catches per hour of play (median over the run): free 237.2, with Warmth after every event 241.9 (+2.0 %), 1 in 3 231.4 (−2.4 %); all passes 245.2 → 266.0 (+8.5 %).

Zone 8, free: 8.67 h → 8.55 h with Warmth after every event (1.4 % sooner), 8.56 h at 1 in 3 (1.3 %). Windows outside the rev 39 range with Warmth after every event: none.

### Core Ice rewards (COR-03, spec rev 156)

Every 900 s (the first at 300 s); one reward per account per 900 s (the cooldown equals the clock: a player who stays is never refused). A reward: Coins max(180 s of income, 200 × the best zone's base income) × clamp(share × n, 0.5, 1.5) (here 1: a fair share), and a pet of the best zone from the table (uncommon 52 %, rare 37 %, epic 10.5 %, legendary 0.5 %), titan size, a variant and a Spark grade. The player joins at its next cycle start, walks to the hub and spends 113 s on the event (every tracer at the reference pace: 75 × n^−0.15 s of beam; the solo length is `great_ice_sim`'s line model on CoreIceLogic.STRENGTH: median 113 s, P10–P90 104–124 s, rev 156b). Server hopping is `core_ice_hop_sim`'s (every strategy 4.00 rewards an hour with the cooldown). Core Warmth on as above. Both full-reward routes must meet the pacing windows. The last two columns isolate reward effects.

| Milestone | Window | **(g) gated, free** | (g) + Core Ice, every event | (g) + Core Ice, 1 in 3 | Every event, Coins only (no pet) | Every event, the pet not counted as found |
|---|---|---|---|---|---|---|
| first pet | 15 s–35 s | **30 s** | 30 s | 30 s | 30 s | 30 s |
| Heat Gun (heater 2) | 45 s–110 s | **69 s** | 69 s | 69 s | 69 s | 69 s |
| exhibit full (4 slots) | 30 s–4.0 min | **117 s** | 115 s | 116 s | 115 s | 115 s |
| zone 2 Amber Quarry | 4.0 min–6.0 min | **5.2 min** | 5.2 min | 5.2 min | 5.2 min | 5.2 min |
| zone 3 Coral Tide | 12.0 min–17.0 min | **14.8 min** | 15.4 min | 15.3 min | 16.2 min | 15.5 min |
| zone 4 Pine Gorge | 27.0 min–38.0 min | **30.3 min** | 29.8 min | 30.2 min | 31.6 min | 29.9 min |
| zone 5 Obsidian Forge | 55.0 min–80.0 min | **61.0 min** | 57.6 min | 59.6 min | 63.4 min | 58.2 min |
| zone 6 Mushroom Grotto | 108.0 min–2.60 h | **2.09 h** | 112.8 min | 2.03 h | 2.04 h | 113.0 min |
| zone 7 Polar Observatory | 3.60 h–5.00 h | **4.12 h** | 3.74 h | 3.98 h | 4.32 h | 3.81 h |
| zone 8 Sanctuary | 7.00 h–9.50 h | **8.67 h** | 7.92 h | 8.55 h | 8.89 h | 7.95 h |

Pets per hour from Core Ice for a player who joins every event: 4.00 per hour of play (median; the clock's 4.00 less the events missed while walking or before the first), 1 in 3: 1.30. By tier per hour at 4 events an hour (rewards drawn in the runs, every event joined):

| Stage | Rewards drawn | uncommon | rare | epic | legendary | Coins / 15 min of income | Pet beats the best shown | Pet / best shown (median) |
|---|---|---|---|---|---|---|---|---|
| The table (any zone, 4 an hour) | - | 2.08 | 1.48 | 0.42 | 0.02 | - | - | - |
| Starter (Birch or Amber is the best zone) | 179 | 2.15 | 1.30 | 0.54 | 0.02 | 19.3 % | 32.4 % | ×0.69 |
| Zone 8 (the Radiant Scar) | 9626 | 2.06 | 1.51 | 0.41 | 0.02 | 20.0 % | 2.1 % | ×0.03 |

Catches per hour: 237.2 → 181.6 (−23.4 %; the events' time is not catching). Zone 8, free: 8.67 h → 7.92 h every event (8.6 % sooner), 8.55 h at 1 in 3. Windows outside the rev 39 range with every event: none.

### Crack shapes' thaw effort (spec rev 161)

Since rev 161 a layer is lines, a big set or a cluster of circles, ovals, squares or stars. The gate (g) thaws every block in its class seconds (ICE-07 holds the hand within ±15 % of them). Here each class's thaw work is scaled by the hand's measured time over its class seconds (`tools/sim/out/thaw_effort.json`, trace_sim's ICE-07 active hand): **natural mix** small ×1.028, medium ×1.008, large ×1.004, titan ×1.006, core ×1.002; **costliest forced set per class** (every layer that set; a bound) small ×1.058, medium ×1.046, large ×1.037, titan ×1.033, core ×1.024 (small cluster:star, medium cluster:star, large cluster:star, titan cluster:circle, core cluster:circle). Same seeds as (g); not gated (report).

| Milestone | Window | **(g) gated, class seconds** | Natural crack mix | Costliest set everywhere |
|---|---|---|---|---|
| first pet | 15 s–35 s | **30 s** | 30 s | 30 s |
| Heat Gun (heater 2) | 45 s–110 s | **69 s** | 70 s | 70 s |
| exhibit full (4 slots) | 30 s–4.0 min | **117 s** | 118 s | 119 s |
| zone 2 Amber Quarry | 4.0 min–6.0 min | **5.2 min** | 5.2 min | 5.2 min |
| zone 3 Coral Tide | 12.0 min–17.0 min | **14.8 min** | 15.1 min | 14.8 min |
| zone 4 Pine Gorge | 27.0 min–38.0 min | **30.3 min** | 30.3 min | 30.1 min |
| zone 5 Obsidian Forge | 55.0 min–80.0 min | **61.0 min** | 59.0 min | 60.4 min |
| zone 6 Mushroom Grotto | 108.0 min–2.60 h | **2.09 h** | 2.08 h | 2.02 h |
| zone 7 Polar Observatory | 3.60 h–5.00 h | **4.12 h** | 4.05 h | 4.13 h |
| zone 8 Sanctuary | 7.00 h–9.50 h | **8.67 h** | 8.67 h | 8.73 h |

Windows outside the rev 39 range: natural mix none; costliest set everywhere none. Catches per hour 237.2 → 228.8 (natural, −3.5 %), 229.0 (costliest, −3.5 %).

## Spec rev 150: zone species gate and active play (R13, R8)

Owner 2026-12-08: a player must not open every zone standing AFK, and active play should pay more. **Species gate:** unlocking zone k + 1 needs its Coins and EconomyData `zoneGate.need` species of zone k found (the Bestiary's found flag). **Active play:** exhibit income ×1.25 for 180 s after each own catch, from amber on (the guided Birch start keeps the FTU-01 pacing); an AFK player's income is unchanged. economy_model turns both on with the pet meta, so (g) has them, and it now draws a species only while its R25 condition holds (night, Aurora Night; the Heartwood's inner-only species never spawn in the modelled fields). The model finds species only by catching (no trades, Embers, comets or Core Ice pets: conservative). While a gate is short the modelled player takes a thawable "???" block (R2) of its top zone before the best-paying one; it keeps saving for the zone. **AFK:** a player who catches nothing never meets a gate, so no zone opens for it; its income and collector are as before.

| Zone | Window (§1) | Rev 149 model | + species conditions | + species gate | + active play, no gate | **(g) gate and active play** |
|---|---|---|---|---|---|---|
| zone 2 Amber Quarry | 4.0 min–6.0 min | 5.1 min | 5.1 min | 5.2 min | 5.1 min | **5.2 min OK** |
| zone 3 Coral Tide | 12.0 min–17.0 min | 15.3 min | 15.3 min | 15.7 min | 14.5 min | **14.8 min OK** |
| zone 4 Pine Gorge | 27.0 min–38.0 min | 32.9 min | 32.9 min | 33.4 min | 30.0 min | **30.3 min OK** |
| zone 5 Obsidian Forge | 55.0 min–80.0 min | 64.7 min | 64.8 min | 67.4 min | 60.3 min | **61.0 min OK** |
| zone 6 Mushroom Grotto | 108.0 min–2.60 h | 2.29 h | 2.30 h | 2.33 h | 2.01 h | **2.09 h OK** |
| zone 7 Polar Observatory | 3.60 h–5.00 h | 4.50 h | 4.58 h | 4.58 h | 4.04 h | **4.12 h OK** |
| zone 8 Sanctuary | 7.00 h–9.50 h | 10.06 h | 10.05 h | 10.03 h | 8.42 h | **8.67 h OK** |

Per gate on (g) (200 runs). Species and Coins times count from the previous zone's unlock (the first gate: from the join). "Held" = runs where the last species came after the Coins were in hand (wallet + collector); "unlock − Coins" includes the walk to the barrier and the pen trip (limits: held at most 25.0 %, P90 at most 5.0 min; a count above the zone's unconditioned Common–Rare species fails too).

| Unlock | Needs | Of the zone's species (unconditioned Common–Rare) | Species found P50 / P90 | Coins in hand P10 / P50 | Held | Unlock − Coins P50 / P90 |
|---|---|---|---|---|---|---|
| amber | 4 birch species | 17 (13) | 100 s / 118 s | 2.2 min / 4.2 min | 1.0 % | 58 s / 91 s |
| coral | 5 amber species | 17 (13) | 5.3 min / 6.5 min | 3.8 min / 8.7 min | 15.0 % | 79 s / 2.5 min |
| pine | 7 coral species | 17 (12) | 7.4 min / 9.9 min | 5.7 min / 14.0 min | 9.5 % | 88 s / 2.1 min |
| forge | 7 pine species | 17 (7) | 8.7 min / 12.9 min | 15.5 min / 28.2 min | 0.5 % | 98 s / 98 s |
| grotto | 9 forge species | 19 (9) | 10.6 min / 28.5 min | 25.9 min / 65.1 min | 0.0 % | 104 s / 106 s |
| polar | 8 grotto species | 21 (8) | 3.1 min / 14.1 min | 77.9 min / 2.00 h | 0.0 % | 102 s / 107 s |
| sanctum | 6 polar species | 20 (6) | 3.3 min / 16.3 min | 3.46 h / 4.49 h | 0.0 % | 105 s / 105 s |

Active play on (g): Coins it added over the free run, median 21.0T; zone 8 10.03 h without it → 8.67 h with it.

## Summary

- G1: free-profile windows with every rev 55 system on and the rev 106 overheats and tool rows (live model, rev 51 prices, Spark on): 10/10 in range.
- Comets (rev 110, farm zone): G1 windows with comets on 10/10; first Legendary-or-rarer catch 7.08 h (no comets 8.49 h).
- G6 (rev 90 Heat):OK: no heater skipped, no class more than one heater early; free Heat bonus at 20 h +25.0 % (median).
- G2: retired (spec rev 168: the daily reward is removed). G3: Field Notes over their limit: none. G4: ×24 stress wallet 5.42e15, kept playing 4.90e15, collector 1.46e15 (clamp 9.01e15). G5: Birch Legendary ★1 Income talent at 8 h +20.3M/s (rises); for the weakest earner not kept −12.5M/s.
- ECO-03 (rev 55 on): zone 8 at 8.67 h (rev 55 off 9.25 h, follow slots not bought 8.94 h); first Legendary-or-rarer catch 8.49 h (rev 55 off 5.48 h); kinds that do not earn a slot at 8 h for the weakest earner: Income, Thaw speed, Catch speed, Catch Coins, Collector, Heat; stale talent slots at 8 h: median 1.
- Free peak wallet max 1.02e14 (limit 1.00e15; runs above: 0).
- Spark mean factor of all catches 1.0227.
- Waits over their limit (accepted for the vertical slice, coordinator 2026-12-04; to be measured in playtests): zone 2 2.7 min (limit 2.0 min, ends with zone 3 unlock); zone 4 6.5 min (limit 5.0 min, ends with zone 5 unlock); zone 5 20.7 min (limit 10.0 min, ends with zone 6 unlock); zone 6 42.9 min (limit 10.0 min, ends with zone 7 unlock); zone 7 59.4 min (limit 15.0 min, ends with zone 8 unlock); zone 8 3.05 h (limit 15.0 min, ends with Solar Forge).
- One-way trips to a zone entry over 60 s (ECO-01-AC3 gate, spec rev 100: Speed 0..48, 64 studs/s at max): none.
- Field Notes over 1.5 × time in zone (gate): none.
- OVH-03-AC6 (rev 106 / 109, novice hand): overheats per zone, (g) gated: forge 4.2/100 attempts, 3.9 % of farm time; grotto 6.1/100 attempts, 5.6 % of farm time; polar 10.6/100 attempts, 9.4 % of farm time; sanctum 21.7/100 attempts, 18.3 % of farm time; Overdrive everywhere (reported): forge 4.6/100 attempts, 4.3 % of farm time; grotto 9.4/100 attempts, 9.1 % of farm time; polar 14.0/100 attempts, 12.9 % of farm time; sanctum 30.9/100 attempts, 27.1 % of farm time; the same without the tool rows: amber 69.5/100 attempts, 72.1 % of farm time; coral 12.8/100 attempts, 12.7 % of farm time; pine 15.1/100 attempts, 14.5 % of farm time; forge 77.3/100 attempts, 73.7 % of farm time; grotto 72.8/100 attempts, 70.0 % of farm time. Zone 8 at 8.67 h (Overdrive everywhere 9.19 h, Normal only 8.30 h, rows not bought never, rev 106 off 8.04 h).
- Tool sink share of all Coins spent: free 10.7 % (20.00 h), 13.0 % (first 14.00 h); all passes 10.6 %. Tool levels bought after the next zone's unlock: none.
- Rev 150: species gate held a zone after its Coins in at most 15.0 % of runs (worst P90 wait after the Coins 2.5 min); active play ×1.25 for 180 s from amber: zone 8 10.06 h (rev 149 model) → 8.67 h.
- COR-02 Core Warmth (report, upper bound every event): zone 8 8.67 h → 8.55 h; windows moved out of range: none.
- COR-03 Core Ice rewards (every event and one in three gated, rev 199): zone 8 8.67 h → 7.92 h; 4.00 reward pets per hour of play; windows moved out of range: none.
- Rev 161 crack shapes (report): zone 8 8.67 h → 8.67 h at the measured natural mix, 8.73 h with the costliest set everywhere; windows moved out of range: none / none.
- ECO-01-AC2 (zones 1–3, 4 min): zone 1 87 s, zone 2 2.7 min, zone 3 3.3 min; over: none.
- Gate failures: none.

