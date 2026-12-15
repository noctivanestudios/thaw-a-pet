# SAFE-06 | Integration checks

R255 verified offer removal and reset. R256 and R257 delivered review after pending saves and checked the final holder. Owner-lock advice for reviewed pets was misleading. bf5d5031 corrected the hint and R257 checked both labels. The picker screenshot and independent review remain open.

Evidence in docs/qa/release-254 through release-258 and f0cacd0b. The integrated offline selection passed 295 tests with 5 skips. Both builds passed with zero warnings. This is a working record pending independent signoff.

Independent Astra verified R259 screenshots and R260 anomaly detection. R261 used ProfileStore.Mock:MessageAsync through the staff-originated inbox. Freeze and two identical releases generated only two applied audit rows. Synthetic actor only.

## Independent regression review on 7ab91969 and follow-up fixes

The previous suite did not race a completed recovery against rollback or a review against approval of a two-pet reversal. A noncanonical duplicate could return from a snapshot, and a reversal preview admitted a reviewed pet. With `8df1260e`, a new recovery mark blocks the old snapshot at preview and under the session lock. A review on pet two leaves the first owner lock intact, with zero pending markers or new ledger. A clean rollback still reopened a cleared review and a damaged snapshot inherited that stale reason. Both failed assertions passed after `0b92e2a5`. The historical v6 reader refused a v7 save. The accept policy test now covers a blocked inviter as well as a blocked recipient.

Independent test commit `60e2a960` exercises the registered admin handlers on offline sessions. [Detailed findings and acceptance evidence](../qa/2026-12-13-safe-06-07-offline.md) include 32 passing Recovery and 32 passing TradeJournal cases. No unresolved test finding in this scope. Existing Mock and desktop evidence remains separate from this offline review.
