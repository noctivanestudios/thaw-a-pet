# Codex audit 2026-12-09: code findings (H1, M1, M2, M3, M6, L2)

Codex audited `integration-10` at c53d365 (`C:/Noctivane/Sandbox/thaw-a-pet/coord/CODEX-AUDIT-2026-12-09.md`).
The fixes are on branch `fix/codex-audit-1209`, which was not merged. The work was offline: no Studio.

Out of scope here (other agents and the owner):

- H2: the Heartwood far view.
- M4: the shrine in LogicLint.
- M5: the Heartwood light count.
- L1: the hub paving.

| ID | Claim | Verdict | Evidence | Fix | Commit |
|---|---|---|---|---|---|
| H1 | A lost trade-index write lets a rollback restore a pet the receiver still owns (`admin/server/Locked.luau:548`) | CONFIRMED | Code path:<br>• the rollback checks only `JournalStore.readIndex`;<br>• `Journal.drainIndex` drops an entry after 5 failures ("ledger keeps it");<br>• the queue lives in memory;<br>• the revert ignores the `indexTrade` result. | Adds `TradeJournal.tradesAfter` (the `stats.trades` watermark, raised in `apply` as the pets move). It is checked in the rollback preview and again under the lock. | d6f4286 |
| M1 | Erasure can miss a ledger when its index entry is dropped or pruned (`TradeStore.luau:60`) | CONFIRMED | Same best-effort index. Ledger keys have no `{UserId}` pattern, so RTBF templates cannot match them (Creator Docs RTBF page). | `commit` step 1b writes the trade id `open` into both indexes before `pendingTrade` and the ledger. A failure aborts with `index`. The erasure note covers ids pruned past 5,000. | d6f4286 |
| M2 | A failed config read leaves the pause unwatched (`LiveOps.luau:259`) | CONFIRMED | Code path: one `pcall` and an early return, with `paused` left false. The first `reconcile` can run due ops before the config answers. | The read is retried (`CONFIG_RETRY`). Boosts and due ops are held until it is known (`LiveOpsLogic.holds`). | ecf4d00 |
| M3 | Delayed receipts truncate paid boost or festival time (`Purchases.luau:201`) | CONFIRMED | Code path: `extendUntil` caps at now + max, and the handler returns true. The prompt room check does not cover receipts that settle later. | `PurchaseLogic.extendPaid` grants every bought minute. The caps gate the prompt only, and `extendUntil` never shortens. Spec rev 163 vouchers (draft) are the long-term design. | 286fd94 |
| M6 | One rename charges the same bucket twice (`PetNames.luau:265`) | CONFIRMED | Reproduced with the real RateLimit:<br>• shared key: `ok,ok,rate,rate,rate,rate`;<br>• own key: `ok,ok,ok,cooldown,rate,rate`. | `PetNameLogic.LIMITS` gives the handler its own key, `PetRenameAccept`. | 56ca367 |
| L2 | The leave test expects a sight entry that the setup clears (`Ice06Engine.spec.luau:321`) | CONFIRMED | Studio batch B1 F2 (`docs/qa/STUDIO-BATCH-B1-2026-12-09.md`). `setReservation` clears `block.sight`. | The test seeds the entry. | d9bf8c2 |

## Regression specs

| Spec | New tests | Without the fix |
|---|---|---|
| `tests/TradeJournal.spec.luau` | "Codex M1" ×2, "Codex H1", and a crash after `indexed` | 4 failures |
| `tests/LiveOps.spec.luau` | "Codex M2" (hold matrix, retry waits 2,5,10, the last delay repeats) | n/a: the functions are new |
| `tests/Purchases.spec.luau` | "Codex M3" (pure rules and a delayed Heat Rush receipt through the router, redelivered once) | 1 failure |
| `tests/Rename.spec.luau` | "Codex M6" offline, and the Guard-charged burst in the engine | 1 failure |
| `tests/Ice06Engine.spec.luau` | The leave test, fixed | Studio F2 |

## Checks (worktree, 2026-12-09)

- `node tools/rbx-check.mjs`: PASS.
  - Format OK, 0 lint and type errors, 498 files compiled, Rojo build OK.
  - One earlier warning: BeamController locals.
- `node tools/admin-check.mjs`: PASS.
- `lune run tools/sim/run_specs.luau --dom` over 20 specs (trade, journal, admin, data, live-ops, purchases, shop, achievements, economy, guard, ice06): 174 passed, 0 failed, 35 skipped (engine tests).
- `Rename.spec` (no `--dom`): 6 passed, 5 skipped.
- `Products.spec` does not load offline because it needs MarketplaceService. It does the same on c53d365.

## Still to verify in Studio (next batch)

- TradeEngine: both index entries `open`, then `committed`.
- Rename engine: the Guard-charged burst.
- PurchasesEngine: the uncapped boost.
- Ice06Engine: the leave test.
- LiveOps: `held` is false after start when the config reads.
