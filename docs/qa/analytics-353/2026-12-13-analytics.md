# ANA-01 offline journey, 2026-12-13

Base `7e7d99ba`. Scope follows `design/features.json` lines 7663–7690 and `design/GAME_SPEC.md` §12. No Studio session, external event, marketplace transaction or live data access.

| Criterion | Status | Evidence |
| --- | --- | --- |
| ANA-01-AC1 fresh player through biome two, Core Ice, trade and test purchase | Partial, playtest outstanding | Nine ordered recorder checkpoints passed. Input, world geometry, concurrent players, network and backend delivery remain unverified. |

## Findings

1. **Medium, fixed.** Grant the fixture's first pet with a 3.25 second chase. With the base modules the recorder failed at `analytics_journey:220: expected 3.25 seconds, got 1`. The numeric value was rarity tier and the block class and weather were absent. `Catch` now passes elapsed server time to `Rewards.grant`. `PetCaught` uses seconds as its value (zero for instant awards), retaining rarity and grade as fields 1 and 2. Field 3 combines `class|weather` to fit the existing three fields. Reports reading the old numeric tier must switch to field 1 for rarity. Core Ice uses the block class `core`.
2. **Medium, fixed.** With only the original `Catch` module restored the same test stopped at `analytics_journey:250: refreeze rarity`. The old unconditional call also ran on block allocation failure. Resume the runner at the end of a freeze with a safe position. A successful spawn now sends one `CatchRefrozen` with reason and rarity. A nil spawn discards the prize and sends none. The fixture deliberately produces the diagnostic `[rewards] prize 00000000-0000-4000-8000-000000000006 discarded: no room to refreeze`.
3. **Medium, open analytics limitation.** A trade settled only on load may miss `TradeCompleted`. A crash before and after normal emission can leave the same saved pending trade. `TradeJournal.commit` calls the final save without waiting for confirmation, then `Trade.afterApply` emits. The fixture replays the recipient's last confirmed snapshot via `Trade.settle` after normal emission. The ledger reapplies the gift and the recorder sees no duplicate. Adding a direct event to settlement would count that replay twice. No trade changes. Use the committed journal for reconciliation before relying on analytics counts across crashes.

## Reproduction and results

Run from the repository root using the pinned tools. The new fixture runs in its own Lune process.

| Command | Result |
| --- | --- |
| `lune run tools/sim/analytics_journey.luau` | Passed. Repeated with the changed modules from `f852cd72` via temporary Lune overrides, also passed. |
| `lune run tools/sim/run_specs.luau --dom Analytics.spec Purchases.spec Trade.spec TradeJournal.spec CoreIce.spec Spark.spec Qlt02.spec` | 108 passed, 0 failed, 5 player-only skips. One AnalyticsService test and two each in Qlt02 and Spark. |
| `node tools/rbx-check.mjs` | Security audit, format, lint/types, compilation of 655 files and temporary Rojo build passed. Zero errors and warnings. |
| `stylua --check tools/sim/analytics_journey.luau` and `selene tools/sim/analytics_journey.luau` | Passed. |
| `git apply --check` on the two source diffs against integration-10 | Clean at inspection time. No edits to the serving worktree. |

The recorder compares the complete sequence at each checkpoint, including economy transaction types. A fresh migrated profile receives simulated input milestones twice. The two grants use synthetic durations. Coins and the collection gate are seeded before buying and unlocking. The real Core Ice handlers receive repeated join and crack callbacks for a synthetic block. The trade uses two profiles, repeated confirmation and repeated countdown completion. A local voucher receipt fails its first save, succeeds on retry and is replayed.

1. `Spawned,IceTargeted,TraceStarted,TraceCompleted`
2. `NewSpecies,Catch,PetCaught,FirstPet`
3. `Catch,PetCaught,SecondPet`
4. `CatchRefrozen`
5. `Heater,FirstUpgrade,HeaterBought`
6. `Zone,ZoneUnlocked,SecondZone`
7. `CoreIceJoined,CoreIce,NewSpecies,Catch,PetCaught,CoreIceRewarded,CoreIceEnd`
8. `TradeCompleted,NewSpecies,TradeCompleted` (one completion per participant)
9. `IAP,PurchaseConfirmed`

For release verification, repeat AC1 with a fresh player and second participant in the authorized test place. Capture actual trace triggers, chase duration and the server recorder against the sequence above, then verify delivery with test data. Other §12 events outside this journey, Gate D device checks, first-session timing and first-ten-minute errors remain outside this offline result.
