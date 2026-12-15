# R254 · Wallet and journal verification

**56 distinct tests passed in solo Studio on 4281dedd.** [Execution evidence](results.json) includes the QA runner results, wallet samples, closed journal window, startup messages and warnings.

## Test scope

Rojo matched the twelve changed source and test modules. The existing local scratch matched all 634 managed sources and 634 editor buffers both before and after Play. The owner was already in Play and stayed untouched. Owner Edit comparison was unavailable.

The isolated place had place ID and universe ID zero, no LiveDevData flag, a mock profile store and memory-only suspicion records. The two local silence scripts were enabled. Probing all 62 sound roles reached zero constructors. The local server and client each reported zero playing sounds and zero game audio sources on exit. No new window, file save, production data, real purchases or account changes were needed. The scratch returned to Edit.

## Engine checks

| Suite | Distinct cases passed | Notes |
|---|---:|---|
| EconomyDays.spec | 5 | In-memory ledger tests |
| Journal.spec | 42 | Journal and store fixtures |
| EconomyGuard.spec | 3 | Reconciliation and per-source checks |
| Guard.spec | 6 | The substring filter also matched the three EconomyGuard cases. The named result list confirms six Guard cases. |
| SuspicionEngine.spec | Pending | Its setup requires an isolated server with exactly two named participants. This assignment allowed only solo Play. |

Each suite used the existing Studio QA runTests hook with one loaded player. The client started 52 controllers and reported ready at 10.98 s. The server announced 49 systems and world ready at 10.32 s. Both sides had zero errors. No cyclic or recursive module load, infinite yield, or failed startup appeared. Warnings were unavailable experience configuration on the local server and the known 203785492 asset type mismatch.

## Ordinary wallet activity

A temporary scratch server probe used four post-thaw test prizes with the real Rewards.grant path, collector payouts through the QA exhibit hook, and buyUpgrade through the normal server price and spend path. The probe began with a fresh zero balance. No direct coin setter was used. This checks the economy path after a catch, not physical tracing or chase input. The temporary probe was removed after each sample.

- Each reward paid 15 coins. The collector paid 2, 13 and 43 coins across three collections.
- Two early attempts to buy the Heat Gun were refused with `not enough coins` and no debit. At 118 coins, the purchase debited 100 once and moved heater tier 1 to 2.
- The guard heartbeat showed Catch 60 and Income 58. The clock advanced naturally through the UTC minute boundary. The closed journal recorded 0 + 60 + 58 − 100 = 18, with `counterDrop=false`, lifetime earnings 118 and no open window at the final sample.
- No `econ.*` counters appeared before or after closure. Suspicion writes remained zero. The Guard rejection test separately exercised the title handler twice across two invocations. Its non-economic `net.forge` count changed from 0 to 4 to 8. This was not an entirely signal-free session.

The test does not establish live persistence, full-volume false-positive rates or two-client behavior.
