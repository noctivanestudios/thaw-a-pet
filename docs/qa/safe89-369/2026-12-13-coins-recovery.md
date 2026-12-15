# SAFE-08 and SAFE-09 offline QA · 2026-12-13

Base `d804fde3`. Tested the coordinator's copies of `admin/server/RecoveryKind.luau` (Git blob `7e81d4d1`) and `src/server/Data/EconomyDays.luau` (`fc0b76b2`) in isolation. This branch supplies tests and evidence only. Use both runtime changes with the new recovery tests.

## Findings

1. **High · Missing offline debit history.** With one trusted `coinsClaw` for 120 against a 100 balance, the original console adapter saved the receipt, zero balance and one audit with 20 outstanding. Both the journal and `E_1` were empty. The regression failed on the original adapter with `[string "tests/Recovery.spec.luau"]:824: no attempt to write page`. The candidate posts the actual 100 debit. Simulating a committed write with a lost reply separately for the page, head and day leaves the step retryable. After retry and replay, one searchable window, one large-change event, one reconciled daily debit, one profile write and one applied audit remain.
2. **Medium · Retry doubled the daily debit.** Lose the daily acknowledgement, merge 32 hourly credits, resume the same case. With the first adapter fix and original ledger, `[string "tests/Recovery.spec.luau"]:907: expected 100, got 200`. The profile was debited once. Keeping the recovery ID for its retained day fixes the report. Resume and replay preserve both daily rows and the 32 Coins subsequently earned.

## Acceptance evidence

| Criteria | Result | Evidence |
| --- | --- | --- |
| SAFE-08 AC1–2 | Pass offline | Journal and EconomyDays check reference limits, 40 UTC days, 35 retained, encoded size and keys. CoinHistory uses Wallet, Journal and Reader with memory ports. Income, a simulated pack reference, achievement and 40% spend move 1,000 to 900. A withheld grant and refused purchase do not alter totals. Zero budget defers normal flush. |
| SAFE-08 AC3 | Partial | Reader returns reconciled, drift 250 and earned-counter decrease states. A lost daily response plus midnight rejoin retains one copy of each window. Foreign, corrupt or unavailable daily data leaves the window view intact. Published-dev UI remains open. |
| SAFE-09 AC1–2 | Pass on supplied operations | Recovery tests check the two-hop duplicate, independent branch, returned gift, capped debit, foreign cases and stale ownership. Every simulated interruption now checks the saved receipt prefix and both uninvolved profiles by deep equality. Resume and replay compare all audits to receipts. |
| SAFE-09 AC3 | Open | These fixtures supply trusted operations. On the base revision CaseKind builds duplicate removal and item actions. It does not derive the full combined return and debit plan. Verify evidence generation and three-account reversal separately. |
| Both AC4 | Open | Reviewed the [SAFE-08](../../reviews/2026-12-13-codex-tests-SAFE-08.md) and [SAFE-09](../../reviews/2026-12-13-codex-tests-SAFE-09.md) records. Integrate these findings there and check final runtime revisions. |

## Checks

```text
lune run tools/sim/run_specs.luau --dom Journal.spec EconomyDays.spec EconomyGuard.spec JournalBoundaries.spec Recovery.spec StaffAdmin.spec ReceiptJournal.spec TradeJournal.spec CoinHistory.spec
```

The original eight specs passed 102/102. The revised set passed 108/108 with zero skips. The new checks include legacy marker fallback after dropping the optional index and pruning when its day rolls out. `stylua --check src tests admin`, `selene src tests admin`, `lune run tools/compile-check.luau src tests admin` (665 files), game and admin Rojo sourcemaps, `luau-lsp analyze` against each map and `git diff --check` passed. The language server emitted only its file-watcher registration warning. An earlier formatting error in RecoveryKind lines 58–60 was gone in the final candidate.

No Studio, published dev sessions, real DataStores or purchases. The in-memory scheduler cannot prove cross-server delivery or mixed-version retention of the new recovery IDs.
