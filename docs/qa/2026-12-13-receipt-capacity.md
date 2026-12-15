# QLT-03 and SHP-01 receipt rollback at capacity

13 December 2026 · offline snapshot `bea4f4ef8879518f454c883908273ecfee98ba5c`

**High · failed save removes a confirmed receipt from memory.** A recent active purchase paid twice after a different receipt failed to save. The second unit and the lifetime bought counter both increased. The retired Starter Pack and Thaw Charge grant nothing themselves. A failed attempt to record either one can remove a prior paid receipt. No live transaction, player account or production store was involved.

| Scenario | Expected | Measured |
| --- | --- | --- |
| Existing QLT-03, NoPetSales and Purchases specs | All green | 35 passed, 0 skipped |
| 299 confirmed purchases, then one failed save and a redelivery of the first purchase | Duplicate, unchanged goods | 9/9 pass |
| 300 confirmed purchases, then the same sequence | Duplicate, unchanged goods | 9/9 fail. In-memory receipts fell to 299 while saved receipts remained 300. Festival units and bought both rose from 300 to 301. |

## Reproduction

Run the [local regression](progression-boundary/receipts.luau) from the repository root. It calls the real receipt router, Products, PurchaseLogic and VoucherLogic.purchase with a local save double and synthetic product mappings. Confirm 299 or 300 distinct Festival receipts spaced 6,000 seconds apart starting 30 days ago. All remain within the 90-day retention window. Fail the next save once through refusal, an exception or a stale confirmation for each of starter, charge and festival. Redeliver the first confirmed purchase in the same session. The saved copy contains its ID throughout the failed write. The failed receipt itself has no pending grant.

```bash
s=/c/Noctivane/Tools/ContextEconomy/run-summarized.sh
p=docs/qa/progression-boundary/receipts.luau
"$s" -l progress-specs -- lune run tools/sim/run_specs.luau --dom Purchases.spec NoPetSales.spec Qlt03.spec
"$s" -l progress-check -- stylua --check "$p"
"$s" -l progress-lint -- selene "$p"
"$s" -l progress-compile -- lune run tools/compile-check.luau "$p"
"$s" -l progress-regression -- lune run "$p"
```

Probe format, lint and compile passed. The regression exited 1. Selected output follows.

```text
starter refuse | saved 299, memory 299, oldest true, replay duplicate, festival 299, bought 299
starter refuse | saved 300, memory 299, oldest false, replay granted, festival 301, bought 301
charge throw | saved 300, memory 299, oldest false, replay granted, festival 301, bought 301
active stale | saved 300, memory 299, oldest false, replay granted, festival 301, bought 301
C:\Noctivane\Sandbox\thaw-a-pet\progression-boundary\docs/qa/progression-boundary/receipts:113: 9 cases lost an earlier receipt on an unconfirmed save
```

## Cause and acceptance

[PurchaseLogic.record and recordResolved](../../src/shared/Logic/PurchaseLogic.luau#L127) both prune the ledger before persistence. At 301 entries this removes the oldest settled ID. On failure [Receipts.persist](../../src/server/Systems/Receipts.luau#L144) calls [unrecord](../../src/shared/Logic/PurchaseLogic.luau#L158), which removes only the new ID. A later delivery of the old ID misses the duplicate branch. The active grant calls [VoucherLogic.purchase](../../src/server/Systems/Purchases.luau#L152) again.

Preserve all prior entries on rollback and retain the existing successful-save cap and pending-grant protection. The regression should report duplicate for all 18 redeliveries, unchanged inventory and lifetime counters, and exit 0. The existing 150-newer-receipt case and the separate pruning checks do not combine these conditions. This probe measures the in-session result after a failed save. Studio, external redelivery frequency, late writes and real store concurrency remain untested.
