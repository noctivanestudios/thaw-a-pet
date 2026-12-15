# R253 · Release verification on 6b2dc4f5

**All requested engine suites passed in the local mock.** [Measured values and checks](results.json) include three independent reset cycles and two simultaneous negative-ID Studio test players. No production accounts, live stores, actual payment prompts, purchases, new place files or saved Studio changes were used.

## Scope and results

| Acceptance | Test | Result |
|---|---|---|
| ZON-03 fixture isolation | AchievementsEngine | 3 × 5/5. Zero saved or replicated collector residue. |
| SAFE-08 | EconomyDays | 2/2. Forty UTC days reduced to 35 with repeat merges, bounded storage, delayed writes, drift and previous page handling. |
| SAFE-08 and ANL-01 | Journal | 42/42 on the mock store. |
| SAFE-01 and SAFE-05 | SecurityFuzz | 14/14 with two named participants, no skips. Includes the four two-player checks and the final completeness gate. |
| SHP-03 and VOU-04 | ShopEngine | 5/5. Both players received the expected coin and exhibit multipliers, expiry and redeemer identity in the synchronized snapshots. |
| VOU-01–04 and INV-01 | VouchersEngine | 9/9, including failed Festival save, deferred receipt and rollback cases. |

### Reproduction

1. On the already-open local place, verify PlaceId and GameId zero, LiveDevData unset, ProfileStore.Mock, ScratchSilence enabled, replacement character sounds and guarded audio entrypoints. Rojo matched all ten changes relative to f76ecaaf. Scratch matched 631 managed sources and 631 editor buffers. The two extra scripts were the scratch silence safeguards.
2. In solo Play, use the QA reset hook, settle for 650 ms, capture the profile, invoke AchievementsEngine.spec and wait over 5.55 seconds after it returns. Compare the complete profile recursively. Repeat with three fresh resets. Run EconomyDays.spec and Journal.spec with the existing QA test runner, then stop Play.
3. In the same scratch only, verify an in-memory silent guard twice before launch. Start one temporary two-client group. Confirm Studio, place and universe zero, negative test IDs, no LiveDevData, a mock server store, idle players and zero game audio sources on both clients and the server. Use the isolated server QA runner with explicit IDs −2 and −1, in order, for SecurityFuzz.spec, ShopEngine.spec and VouchersEngine.spec. Compare selected state 450 ms after each suite.
4. End the scoped group, restore the original guard and check inventory, source parity and detached guard behavior. No group or extra peer remained. The original guard source and buffer hashes were both 1053756795. All 631 scratch sources and editor buffers matched again. All 62 guarded sound roles produced zero constructor calls.

### Interpretation

The previous timing-dependent collector leak did not recur. Each solo comparison changed only collector.lastAt, lastSeen and stats.playSeconds. After 5.566–5.568 seconds the stored and replicated balances were zero, income multiplier was 1, album bonus was zero, and achievements, huddles and milestone grants were empty. The two-player suites left no differences in the sampled fields; the sample excludes purchase history and other internal bookkeeping.

ShopEngine exercised the real server Festival calculations with test receipts. An unsuccessful save for the second player preserved the voucher, expiry and original name. Successful retry spent one voucher, switched both snapshots to the second name and extended the expiry by exactly 900 seconds. The earlier solo HUD check recorded the shortened display name and 14:58 then 29:56. A supplementary two-client HUD text read failed after the suites with `user_code:1: attempt to index nil with 'JSONEncode'` in the QA probe. Teardown ran immediately. This run proves both server snapshots but does not add rendered peer-label observations.

### Runtime and boundaries

Local Studio reported unavailable experience config, the known 203785492 asset type mismatch, and the expected forced Birch payout refusal during each achievement test. Group startup showed Roblox CoreGui guest and CreatorType errors. The server had zero startup errors. The original owner place was already in Play during inventory and stayed untouched. Its Edit buffer parity therefore remains unverified at this revision. Only the local scratch returned to Edit under QA control.
