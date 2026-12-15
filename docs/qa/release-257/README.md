# R257 · Duplicate incident retest and staff cache · 2026-12-13

**Pass for the requested scope on `c4ac3183`.** The [R256](../release-256/README.md) duplicate now records one incident, the staff review text is corrected and the game server starts StaffAccess. [Runtime results](results.json) contain the per-stage evidence.

## Reproduction and results

In the same disposable 0/0 scratch, three temporary Studio guests A = −2, B = −1 and C = −3 used v7 memory profiles. The QA MCP targeted only their group. QA setup enabled trading on the guests, put each pair six studs apart and used the server's invite, respond, offer, ready and double-confirm paths. The duplicate fixture briefly enabled Suspicion test listeners in memory and supplied an isolated audit port.

1. Trade a normal fawn from A to B. Retain the original hop-zero record and place it under the same ID in C's profile after that trade commits. Trade C to A, leaving B online with the prior copy. Read both ledger entries, three inventories, signal counts and audit rows after settlement.
2. As in R256 both trades committed. C lost its copy. A and B held one frozen hop-one copy each and all pending IDs cleared. Repeating the same setup on the new build removed the redundant case and both refused audit attempts.

| Measurement | R256 | R257 |
| --- | ---: | ---: |
| A pet.dupe signals | 2 | 1 |
| A cases | 2 | 1 |
| Successful holder freezes under c1 | 2 | 2 |
| Refused freezes under c2 | 2 | 0 |
| A score and tier | 49.99 Watch | 49.99 Watch |

The retest separates the redundant case from the observed score. R256 did not establish that the second signal caused the Watch tier. Neither B nor C received a signal in either run. The specific repeat-report issue is resolved in this same-server scenario.

| Check | Result | Evidence |
| --- | --- | --- |
| SAFE-06 pending-save transfer | Pass | Sent a staff review via the Mock inbox after pending IDs matched both LastSavedData records. While committing it remained unhandled for 470 ms. The ledger committed and the receiver alone got the freeze. A repeated send produced one application overall. |
| SAFE-06 offline queue | Pass | During a closed Mock session on C, rechecked absence and queued the same message twice before reload. One audit application and one saved review ID persisted across a second reload. Restored the one-shot Mock wrapper. |
| SAFE-06 manual lock guidance | Pass | PetsQA opened the fawn detail. The Evolve value read “Under review.” and its status read “Under review”, each fitting 357.5 × 30. Release and a second attempted selection showed “Under review” with no selection. VirtualInput opened the live trade picker and the matching ID had the disabled grey 107.5 × 107.5 overlay with the two lock elements. These are widget readings, with no new screenshot. |
| RBAC-01 startup | Pass | Startup log contained StaffAccess and “[server] ready (50 systems)”. No failed startup or unavailable staff read. StaffAccess.role returned no role for three guests and resolved the single configured owner. The staff store name matched the configured channel. No StaffConfig, Rbac or StaffAccess modules appeared in ReplicatedStorage. |
| Automated engine checks | Pass | ServerStorage.QA runTests executed Rbac 4, Freeze 4, PetReg 6, TradeJournal 32 and Data 15. All 61 passed without skips. The four Rbac cases covered role and target rules, grant limits, rolling throttles, revocation and stale cache recovery using memory ports. |

## Limits and teardown

The cache check covers game startup and synthetic test records. No live staff membership, remote subscription refresh, production write or published admin workflow was tested. The offline profile test uses the gap between Mock sessions inside one server. The duplicate sequence does not establish independent cross-server delivery.

Server logs showed zero errors and a warning for an asset 203785492 type mismatch. Each guest logged one warning and ten Roblox CoreGui errors, all “GetBlockedUserIds can not be called for guests!” All four peers were silent, with zero game audio sources. The scratch matched all 645 served source and editor hashes before and after the run, including the separately maintained art and encounter changes. Zero draft mismatches. Temporary group removed, original silent guard hash 1053756795 restored, two existing Edit instances left, no new place files. Only this report and the JSON changed in the QA worktree.
