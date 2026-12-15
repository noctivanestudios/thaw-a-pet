# INV-02 paid recovery delivery

Reviewed offline on 2026-12-13 from `fcb3e0ea`. All records were local test fixtures.

| Check | Result | Evidence |
|---|---|---|
| Legacy paid restore | Pass | A confirmed `c5` with a paid `itemRestore` and no debit proof cannot be previewed or granted. A pre-existing plan sends no message and credits no units. A previously saved receipt repairs the audit without another credit. |
| Live pointer and replay | Pass | A paid debit, its audit and the resulting `i1` review go through CaseKind, RecoveryKind and RecoveryInbox. Redelivery, an interrupted journal write and two console replays produce one credit, one hold, one itemIn event and one restoration audit. |
| Approval and roles | Pass | During audit lookup, revoke the operator or reviewer or change the approval. Keep ordinary reads on the old snapshot. Offline, dispatch and receiving paths refuse the grant. Receiving also refuses a failed roster or approval lookup. |

## Reproduction

On the base adapters the first focused run gave 29 passed and 3 failed. A revoked reviewer or operator could still allow delivery (`expected denied, got applied`) or dispatch (`expected nil, got table`). The offline legacy commit incorrectly succeeded (`expected 1, got 0` failed steps). After the initial role fix the stale approval fixtures reproduced two failures in DebitEvidence. The final adapters inspect the approval and roster through cancelled store transforms after checking the debit.

## Final commands

- `lune run tools/sim/run_specs.luau --dom DebitEvidence.spec Recovery.spec ItemFreeze.spec StaffCommand.spec AdminCommands.spec` passed 62, failed 0, skipped 0.
- `node tools/admin-check.mjs` passed formatting, lint, types, 14 compilations and the admin build with zero warnings.
- `node tools/rbx-check.mjs src/server/Data/RecoveryInbox.luau tests/Recovery.spec.luau tests/DebitEvidence.spec.luau` passed the security audit, formatting, lint, types, three compilations and game build with zero warnings.

The online test uses memory ports and an injected item application callback. Studio, live delivery and real persistence were outside scope. The audit, approval, roster and profile live in separate records. Their checks do not form an atomic cross-store transaction.
