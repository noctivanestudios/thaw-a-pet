# Codex checkpoint 2: ice-01 fixes, PET-01, UPG-01, client fixes (2026-12-03)

Codex (gpt-6.2-sol, medium) did a read-only review of `2295fbf..a493d47` on `main`. I checked every finding against the code before acting on it.

| # | Severity | Finding | Resolution |
|---|---|---|---|
| 1 | Medium | `BuyUpgrade` and ExhibitAction `buySlot` accepted a request without the expected level, so sending the same request twice bought two levels | **Fixed.** Both remotes now require the level being bought and return `args` without it; a repeated request is refused as `stale` |
| 2 | Medium | Release, Daily and upgrades acknowledge before the profile is written; if the write fails and the server is then lost, the old profile comes back | **No change.** ProfileStore restores the whole profile at once, so Coins, pets and the daily claim roll back together and nothing is gained. Durable commit before acknowledging stays a requirement for trades (TRD-02) |
| 3 | Medium | At the 1e18 cap, subtracting 60 Coins rounds back to the same double, so the purchase is free | **Fixed.** `Economy.MAX_COINS` is now 2^53 - 1 (spec rev 15); the highest price in EconomyData is 3.6e15. New test: "the Coins cap keeps whole-number debits exact" |
| 4 | Medium | A re-frozen block can still be traced for up to 1 s after it expires, until the next sweep | **Valid, handed to branch htr-01**, which owns `Ice.luau` right now. The fix checks `expires` in canTrace and crack |
| 5 | Low | Pets panel filters overflow on a 390 px portrait phone | **Not applicable.** The game is landscape only (default `LandscapeSensor`, no portrait in the spec); the narrowest landscape safe area measured is 666 px wide |
| 6 | Low | Daily card (360 px) clips on narrow safe areas | **Not applicable,** for the same reason: landscape safe areas are 666–750 px wide and 280 px tall, and the card is 360 x 196 |

Codex checked these and found them clean: Coins written only through the Wallet, a second DailyClaim on the same day rejected, release protections, malformed lock and follow requests rejected, and cleanup of followers, heaters and runners.
