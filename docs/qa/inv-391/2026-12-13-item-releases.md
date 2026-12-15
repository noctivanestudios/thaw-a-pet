# INV-02 review of delayed item releases

**Offline result** — passed on `f751135a`. The two server paths now refuse a stale release when a newer anomaly replaces the lock, enlarges it, or arrives after every unit is already frozen. The checked-in probes use isolated Lune processes with disposable profiles and memory audit ports.

## Reproduce

Run from the repository root.

```
lune run tools/sim/run_specs.luau --dom ItemRelease.spec Recovery.spec DebitEvidence.spec ItemFreeze.spec ReceiptJournal.spec Data.spec EarnedItems.spec StaffCommand.spec AdminCommands.spec TradeJournal.spec Journal.spec JournalBoundaries.spec PetReg.spec
lune run docs/qa/inv-391/admin_release.luau
lune run docs/qa/inv-391/staff_release.luau
stylua --check docs/qa/inv-391
selene docs/qa/inv-391
```

The 13 selected suites passed 169 tests with zero failures and zero skips. Both probes exited zero. StyLua and Selene passed, including both probe files. The static project check targeting the new ItemRelease spec also passed on its initial test commit.

## Findings and verification

| Criterion | Finding and evidence |
| --- | --- |
| AC1 and AC4 | **High, resolved**. At `d89119eb`, freeze one of three paid Income Rush units for c7, release it, then install a two-unit trade anomaly. A late explicit c7 release cleared both units. The initial ItemRelease spec reported `expected false, got true`. The fixed path rejects the wrong case and still allows an explicit matching release. |
| AC4 console | **High, resolved**. Preview a release without a case ID, confirm, delay delivery and change the lock. The original Writer and AdminInbox recorded `replacement before another-trade 2 after - 0 audit applied` and `expanded before c7 3 after - 0 audit applied`. At `e540c5a9` and `f751135a` both were refused, with the replacement counts intact. Redelivery created one outcome per message. The unchanged control succeeded. |
| AC4 in-game | **High, resolved**. At `e540c5a9`, a Moderator previewed release of all three held units, then another trade anomaly arrived before confirmation. The visible count remained capped at three. The first fix compared unchanged counts and IDs, producing `Moderator capped applied before 3 after 0 applied 2 refused 0`. Binding the latest accepted trade ID at `f751135a` produced `Moderator capped review changed before 3 after 3 applied 1 refused 1`. Replacement and expansion also preserved the new hold. Helper was denied. Moderator, Admin and Owner could release an unchanged lock. Confirmation tokens failed on replay. |
| AC2 and AC3 | Existing ItemFreeze, ReceiptJournal, Journal, Recovery and trade tests passed. The probes assert the admin outcome in memory. A complete Studio journal sequence remains unverified in this review. |

[Admin delivery](admin_release.luau) uses real Writer, Reader, AdminInbox and audit logic over an intercepted profile message. [Staff confirmation](staff_release.luau) uses Guard, AdminAgent, StaffCommand, AdminInbox and the audit module. It supplies fake player sessions, roster roles, filtering, cap admission and remote transport. Production code supplies the snapshot callback in AdminAgent. No live data, platform requests or Studio were used. Real online and offline delivery on the development channel and visual review remain open.
