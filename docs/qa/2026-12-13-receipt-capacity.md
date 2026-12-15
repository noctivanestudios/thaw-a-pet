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

## Follow-up 15 December 2026: same-timestamp redelivery (branch `fix/receipt-redelivery`)

**Root cause.** The count bound evicted live receipts. When a new receipt pushed the ledger past 300, `PurchaseLogic.prune` dropped the oldest settled ID. It sorted by recorded second and then by PurchaseId. With equal seconds, the lexically smallest ID was evicted, which could be the receipt settled just before. Here, A was settled, B evicted A, and the redelivered A missed the duplicate check and paid again. Fixing tie order alone would not have been enough: any eviction inside the 90-day retention (GAME_SPEC §4 Shop) loses an ID that Roblox can still redeliver.

**Fix.** Receipts now leave the ledger only by age. `prune` drops a receipt only when it is more than 90 days old and its grant is not pending. It never evicts by count, so tie order, arrival order and clock skew between servers cannot evict a receipt. The bound of 300 is enforced before anything is recorded:
- `PurchaseLogic.ledgerFull` counts live receipts, meaning receipts inside the retention, receipts stamped ahead of this server's clock, and pending grants.
- When the ledger is full, `Receipts.process` returns `NotProcessedYet` with the reason "ledger full" for both active and retired products. Roblox redelivers the receipt later, and it settles once older receipts expire.
- `Purchases.refusal` closes product prompts with "unavailable" while the ledger is full, so no new payment enters it.

The stored shape (`purchases[id] = os.time()`) is unchanged, so this needs no migration. An existing ledger above 300 keeps every live entry.

**Evidence (offline, Lune 0.11.0, local logs in `C:/Noctivane/Sandbox/thaw-a-pet/receipt-redelivery/`).**

| Check | Before fix (dev `d7ba83c8`) | After fix |
| --- | --- | --- |
| `ReceiptLedger.spec` same-timestamp regression: 299 or 300 tied settled IDs, A then B (active, retired Starter, retired Charge), redeliver A, then reload | 6/6 cases paid A twice (tokens 3 with active B) | 6/6 pass. A is applied once or waits, including after reload |
| `ReceiptLedger.spec` property test: 120 seeds x 150 steps covering equal, rising and backward clocks, failed, thrown, stale and late saves, pending grants, reloads, ledgers of 0/280/299/300/305, and redelivery of every settled ID inside the retention | Fails at seed 1: legacy ID `old131` evicted and applied again | Pass: 2,780 grants, 50,699 duplicate deliveries, 4,603 "ledger full" refusals, 1,256 other NotProcessedYet, 7,124 tied steps, 1,412 backward clock steps, 904 reloads, 0 violations |
| Receipt and purchase spec set: ReceiptLedger, Purchases, NoPetSales, Qlt03, EarnedItems, ReceiptJournal, Shop, ShopIdValidation, Economy, Achievements, SecurityContract and KillSwitchGates | 90 passed for the nine specs that existed | 125 passed, 0 failed, 0 skipped |
| `progression-boundary/receipts.luau` (above) | n/a | 18/18 duplicate, goods unchanged, exit 0. At 300 the new receipt is refused as "ledger full" before any save |
| `node tools/rbx-check.mjs` | n/a | PASS: 713 files compiled, 0 lint or type errors |

PurchasesEngine, VouchersEngine and Qlt03Engine need Studio Play and were skipped offline. Studio, real receipts, real store concurrency and multi-server redelivery remain untested.

**Residual risks.** A player with 300 live receipts inside 90 days cannot buy products until the oldest expires. Their prompts read "Not available yet." A receipt bought elsewhere waits as NotProcessedYet. Expiry trusts server clocks to within far less than 90 days. A receipt redelivered more than 90 days after it settled is treated as new, which is the spec's retention assumption.
