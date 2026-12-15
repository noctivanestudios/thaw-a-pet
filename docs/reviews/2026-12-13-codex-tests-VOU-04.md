# VOU-04 independent test review

Reviewed `151b3200`. [Commands, results and remaining limits](../qa/vou-389/2026-12-13-vouchers-inventory.md).

| Criterion | Evidence and status |
| --- | --- |
| AC1 | Offline coverage passed for mixed origins, holds, escrow, unlocks, policy, pending trades, wallet refusal and restoration in Vouchers, EarnedItems and the new overlap probe. Coin packs are withdrawn from sale. Their legacy redemption tests still apply. |
| AC2 | Guard rejected extra origin arguments and NaN. A 20-call burst admitted four requests and another after 0.5 seconds. The probe confirmed a failed festival save restores the debit and two subsequent successes update duration and name. Two-player Studio interactions, ability traces, exhibit and VIP presentation remain open. |
| AC3 | VouchersLayout passed. Desktop and phone confirmations, gaps and toast behavior still need judged screenshots. |
| AC4 | The real Analytics wrapper with a local recorder produced IAP and Redeem in Vouchers with amount one and paid-only balances. Earned uses logged their minutes without a sink. Eight Coins sources, eight sinks, IAP and Redeem total 18 transaction names. The engine analytics run remains open. |
| AC5 | This review adds cross-system checks. Existing engine evidence predates this source revision. |

**Coverage finding resolved offline.** The receipt and festival tests exercised failure in isolation. The new [probe](../qa/vou-389/overlap.luau) starts a receipt first, overlaps an earned award, a concurrent redelivery and a provisional festival debit, then verifies exactly one paid credit across five callbacks. It checks ordered analytics and journal payloads so a duplicate source or wrong balance fails even if the final stack appears correct. No implementation defect reproduced. Keep the engine evidence separate from the offline result.
