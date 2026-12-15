# RBAC-01 | Integration checks

R257 checked cache startup. The revision-bound writer now runs in StaffAdmin.spec through Handler with an in-memory store. It checks a real grant, peer and self denial, revocation, stale revision, filter failure, audit, ping and replay. The test checks the emitted message but not its delivery to another server.

Evidence in docs/qa/release-254 through release-258 and f0cacd0b. The integrated offline selection passed 295 tests with 5 skips. Both builds passed with zero warnings. This is a working record pending independent signoff.

Astra closed offline findings on the cold role read, revocation during refresh and dropped-message poll fallback. Tests exercise Rbac.bindRefresh. Published server behavior remains separate.

## Independent follow-up at 14eae19d

The previous console tests sampled grants and observed an emitted ping. StaffAdmin now checks all 24 grant and revoke combinations, a delivered revision and a missed revoke followed by a poll against two independent caches. The original lexical audit missed both replicated join fixtures. The path fix detects both, with zero findings in the clean game build. The independent offline review found no further open test issue for RBAC-01 AC1–4. [Results and reproduction](../qa/2026-12-13-rbac-offline.md) cover the 75 passing tests, the build search and limits of this scope.
