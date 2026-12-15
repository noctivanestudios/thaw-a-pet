# VOU-04 and INV-01 offline integration review

Source `151b3200`, 13 December 2026. No runtime changes. No new gameplay defect reproduced in the tested paths. Engine verification remains open.

## Reproduce

Run in the repository root with the pinned tools. Checks used the studio's `run-summarized.sh` wrapper. Run the probe in its own Lune process because it replaces the simulator's service bindings.

```
node tools/rbx-check.mjs
lune run tools/sim/run_specs.luau --dom Vouchers.spec VouchersLayout.spec VoucherRepair.spec Trade.spec TradeJournal.spec Purchases.spec NoPetSales.spec Achievements.spec Freeze.spec Data.spec Recovery.spec Shop.spec EarnedItems.spec ItemFreeze.spec Journal.spec Suspicion.spec SecurityContract.spec TradeHooks.spec
lune run tools/sim/run_specs.luau --dom AdminActions.spec AdminCommands.spec StaffCommand.spec EarnedRush.spec Analytics.spec
stylua --check docs/qa/vou-389
selene docs/qa/vou-389
lune run docs/qa/vou-389/overlap.luau
```

- The project check passed security, format, lint, type analysis, compilation of 673 files and a temporary Rojo build. The probe passed separate formatting and lint checks.
- The 18 main suites passed 265 cases without skips. The five additional suites passed 41, with one skip in Analytics.spec requiring a real player in Play. Total 306 passed, zero failed, one skipped. The SecurityContract warnings came from deliberate missing-remote, unclassified-reason and throwing-handler fixtures.
- [The probe](overlap.luau) printed six PASS lines. The single warning `[Receipts] incomeRush (offline-389) saved, grant pending: cannot apply now` is the expected result of suspending the festival save during receipt processing.

## Reproduction and results

| Step | Expected and observed |
| --- | --- |
| Let one player wait for policy, then wait for price level. Test 400 against 399, a fractional number, zero, 1001, NaN and a row for another user. | A pending policy blocked the invitation. A pending or invalid price blocked a voucher offer. Matching levels allowed the single unheld paid unit. A string policy flag did not authorize trading. |
| Try all three withdrawn coin packs and pause shop prompts. Suspend one paid Income Rush receipt save, grant a 10-minute achievement reward and attempt a voucher commit. | No prompts. The earned reward stayed inactive. The trade aborted with `grant waiting` before writing the pending marker. |
| Start a duplicate callback and a festival debit while the first receipt is saving. Confirm the receipt, let its duplicate run, fail the festival save and install a separate pending trade marker. | The concurrent callback waited. The saved grant stayed pending, the festival was refunded, and neither stack could be used while closing. The marker was injected independently of the rejected voucher commit. |
| Retry while locked, clear the lock and deliver twice more. Redeem earned, held and escrowed copies. | Five deliveries of one ID yielded one purchase, one item credit and one IAP source. Only the fresh copy was held. Earned went first, then held. The offered copy survived the next use and a direct admin debit. Cancellation released the final copy. Paid analytics balances were 3, 2, 1 including the refunded festival. |
| From 230 minutes grant 10 and 15, then offer each and a one-sided gift of both. Try 15, then 10. | All three offers refused as `bound` with empty escrow. The 15-minute item stayed, the 10-minute item filled exactly four hours, one earned-use event fired and the other profile stayed unchanged. A separate admin credit defaulted to earned and remained untradeable. |
| Retry the refunded festival, then activate another player's festival. Send 20 calls together and two after half a second. | The expiry moved to 15 and 30 minutes with the correct display name each time. Both players had the perk. Four requests reached the handler, then one after refill. |

## Limits

The probe runs actual Guard pipelines, Perks, Purchases, Receipts, Vouchers, Trade, TradeJournal's preflight, AdminItems, AchievementLogic and the Analytics wrapper. It injects fake players, distance, policy and marketplace responses, a receipt lookup, a fixed wall clock, explicit save continuations and local output recorders. It neither exercises real persistence nor models server scheduling or network replication. It calls the achievement reward function directly. The existing achievement suites supply threshold and reload checks.

No Studio, platform service calls, live IDs, real money transactions, production data or UI captures. The remaining work is a two-player Studio run, visual checks on the required frames, and engine checks for replication, backfill notifications and analytics. See the separate [VOU-04](../../reviews/2026-12-13-codex-tests-VOU-04.md) and [INV-01](../../reviews/2026-12-13-codex-tests-INV-01.md) reviews.
