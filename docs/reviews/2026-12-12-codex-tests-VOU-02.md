# VOU-02 integration check

330378c9 restores provisional Festival state before normal release, cancels late confirmations and compares MAX_COINS minus the grant. 5f7f49b9 exercises 151 newer receipts. Legacy coin grants remain routable. No live receipt or crash guarantee tested.

[Local evidence](../qa/dec12-184/README.md) includes a solo Studio run at 51855f67. 25 passed and one multiplayer case skipped. The independent review at 275c2119 flagged ID collisions and tester isolation, addressed in 51855f67. Keep this feature open pending its plan dependencies.
