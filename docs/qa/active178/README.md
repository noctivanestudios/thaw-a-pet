# EXH-02 | Studio Play, 2026-12-12

Astra, one desktop client using a disposable local profile. [Activity.spec](../heartwood77/final-tests.json) passed all four including the pre-Amber case and the collector test. Three pure tests also pass offline. Only an own catch starts this window.

QA tracked the runner by teleport to exercise the real [Amber catch](ex-catch2.txt). This run measures exhibit income and expiry, not pursuit difficulty. Absolute seconds below use the game's clock.

| Game time | Elapsed | Server multiplier | Board and boost row |
| --- | --- | --- | --- |
| 1797043297 | 0 s | 1.25 | lastCatch stored, expiry 1797043477 |
| 1797043321 | 24 s | 1.25 | [Core Warmth and Active bonus](ex-active.jpg), 14.75 px clear, 1.3B/s |
| 1797043476 | 179 s | 1.25 | [Active](ex-justbefore.jpg), 278B Coins |
| 1797043477 | 180 s | 1 | Chip disappears, rate returns to 1.1B/s within this second |
| 1797043478 | 181 s | 1 | [After](ex-ended.jpg), 281B Coins |

[Server trace](ex-server-rate.json) columns are time, multiplier, seconds left, collector balance. [Client trace](ex-client-rate.json) records board and chip visibility. Multiple client samples within a second capture UI refresh order. Displayed rates are rounded. Visual assessment by GPT-6.3 Astra, spacing 5, clarity 4, consistency 5. This is desktop evidence. Physical phone coverage remains deferred by owner (2026-12-08).

[CoreIceEngine](scar-core-tests.json) passed twice across its two cases. A [paid Core reward](ex-core-paid.txt) and a [paid Great Ice fixture](ex-great.txt) each left the multiplier at 1 with the same lastCatch. The disposable Great Ice test called the actual reward path with an eligible contribution, granting one Legendary Cloud Crane and Coins. It bypassed the wait for a natural event. No live profile was used.
