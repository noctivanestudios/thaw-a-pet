# SAFE-08 | Ledger review

Independent Astra review of 6b2dc4f5 reproduced a missing debit with 25 distinct SKUs, repeated batch ids on rejoin, 16,896-byte dense history, a same-second ordering error and generic event references.

Commit 7e7d64fe folds excess SKUs by sink, detaches immutable pending chunks with fresh GUIDs per batch, retains the id across uncertain retries and passes Core, Great and Comet identifiers into Wallet. Daily history stores the field dictionary once and encodes whole amounts in base 36. Same-second adjacent balances order a delayed closing row. Truly ambiguous same-second discontinuities cannot be ordered from balances alone.

Journal and EconomyDays passed 18/18 offline, including dense 35-day round trips up to the maximum exact wallet balance, delayed merges, 25 SKUs and retry deduplication. Game and admin checks passed. The [Studio evidence](../qa/release-253/README.md) covers the earlier build. New runtime checks, re-review and published dev account history remain open. Coin packs now redeem from a fungible paid or earned voucher stack. Ledger references use the server redemption serial for those items. Original PurchaseIds stay on the purchaser's receipt events.
