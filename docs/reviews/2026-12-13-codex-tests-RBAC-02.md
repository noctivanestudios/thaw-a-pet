# RBAC-02 | Integration checks

Review found that a local pause displaced a global one and a console ban could shorten an existing ban. b71ca0ad preserves scope and duration. Sanctions.spec exercises acknowledgement loss. StaffAdmin.spec uses the real shared authorization and roster transform. Cross-server delivery and polling remain open.

Evidence in docs/qa/release-254 through release-258 and f0cacd0b. The integrated offline selection passed 295 tests with 5 skips. Both builds passed with zero warnings. This is a working record pending independent signoff.

StaffAdmin.spec exercises the console handler and revision-bound writer with stale, expired and revoked requests, outage, reason filtering, audit and ping. R261 exercised mock inbox replay. No published cross-server claim.

## Independent follow-up at 14eae19d

The console previously granted a role after a failed queued audit. The regression now passes with f153e51e on both false and missing acknowledgements. Real Staff.audit and Writer.audit also report partial storage failures. The original registry test only enumerated the gate. AdminCommands.spec now loads Writer and Locked.register and drives game ban and boost listeners on local ports. On message loss the single-player ban sweep fired at 20 seconds and the boost poll at 80 seconds. The two builds and game search passed.

AC4 remains open. Wave and tune have permission cells without registered console handlers on this snapshot. The kick in this base has no fallback. The complete outage matrix for game consumers remains unfinished. [Evidence and exact boundaries](../qa/2026-12-13-rbac-offline.md).
