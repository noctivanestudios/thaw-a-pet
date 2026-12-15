# RBAC-03 | Integration checks

R258 checked role menus, private previews, cancellation and 12 px spacing. No write was confirmed in Studio. b71ca0ad binds effects to the original session. c2fb6080 filters persisted reasons and delivers notices. Typed commands, cross-client privacy, and published dev role changes remain open.

Evidence in docs/qa/release-254 through release-258 and f0cacd0b. The integrated offline selection passed 295 tests with 5 skips. Both builds passed with zero warnings. This is a working record pending independent signoff.

R258 panel checks and the read-only StaffCommand security probe (#43) cover panel registration and private cancellation. Typed command delivery across clients is still outstanding.

[Offline command matrix](../qa/rbac-352/README.md) exercised eleven commands and role boundaries. Dev cross-server evidence remains outstanding.

## Independent follow-up at 14eae19d

The matrix now includes four paid and earned item forms and a stale release. The actual /staff server callback runs through Guard with a mock transport. It ignored both nonmember lines, returned seven Moderator commands and required confirmation for a filtered kick. The target and feed each had the matching game audit pair. No open offline handler finding remains. AC5 still needs the cross-client and published evidence for AC2–3. [Results](../qa/2026-12-13-rbac-offline.md) distinguish that scope from prior R258 visual checks.
