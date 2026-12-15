# SAFE-08 and SAFE-09 case evidence · 2026-12-13

Independent offline review from `f751135a` through `3b0a51b9`. The [probe](case_evidence.luau) loads tracked server and admin modules through Lune and supplies fresh in-memory stores.

## Findings

1. **High impact, exact ceiling only.** In `0bb38b47`, spend the configured 90-Coin beam price from 9,007,199,254,740,991 Coins, then credit 90 Income in the same minute. The start and end balances match. Adding all credits to the starting balance exceeded integer precision. Guard returned 1 and the admin adapter printed `proposed amount 1 confirmed true`. Signed differences in `3b0a51b9` yield zero. Even an old false signal no longer authorizes a debit. A real gap of one still produces a one-Coin proposal.
2. **Medium, damaged stored records.** In `397a2c02`, a negative source or fractional sink preserving the calculated gap authorized a debit. An alternate stored reference `060 040` repeated the already confirmed `60 40`. Canonical and numeric validation in `0bb38b47` refused all three. No client path to author those rows was shown.

| Scope | Result in final candidate |
| --- | --- |
| Drift evidence | Guard and suspicion produce a 40-Coin case. Balances 100, 10 and 0 leave 0, 30 and 40 outstanding. Ten stale or unavailable evidence scenarios and ten malformed windows fail closed. |
| Retention | Eight-page rollover invalidates an expired preview. A maximum-value confirmed operation survives the 20-case cap and a repeated batch of 25 signals. |
| Late duplicate audit | No removal before the matching system audit and both branches. A later recheck advances the decision once. Concurrent review, changed sender, read failure and overturn block stale decisions. |
| Privacy | New and legacy player and feed entries project only six public pet fields. The private originals remain intact. |

## Checks

```text
lune run docs/qa/drift-392/case_evidence.luau
lune run tools/sim/run_specs.luau --dom Journal.spec EconomyDays.spec EconomyGuard.spec JournalBoundaries.spec Recovery.spec StaffAdmin.spec ReceiptJournal.spec TradeJournal.spec CoinHistory.spec Suspicion.spec
```

All eight probe groups and 151 specs passed with zero skips. StyLua, Selene, Luau compilation, both Rojo sourcemaps, game and admin type analysis and `git diff --check` passed. The language server reported only its file-watcher capability warning.

The decision uses the case reference, window start and values. It does not separately validate the case timestamp or first and last sample metadata. Damaged timestamp fixtures passed on `397a2c02`. No ordinary producer was shown to create them. Studio, real delivery and the published three-account reversal remain untested.
