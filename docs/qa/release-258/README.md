# R258 · RBAC-03 staff panel · 2026-12-13

**Result** — The owner panel and role-specific fixtures passed the desktop checks on `0e841cfb`. A single client can verify the reply and preview content. Cross-player chat privacy, typed chat delivery and published moderation remain unverified.

## Setup

Only the local 0/0 scratch ran this test using Studio MCP. It started in Mock v7 with a configured local owner, guard enabled and no game audio. The unrelated Studio session was already playing. No operations targeted it. No account permissions, staff roster, real messages, ban records or live settings were changed.

Both at launch and after teardown, scratch matched the current serving tree at 650/650 managed source and editor buffers. During the run EncounterLogic and Encounter.spec changed independently on the serving tree. Those were the only two mismatches against the initial snapshot. The scratch returned to Edit. Both guard checks reported zero source creations across 62 sound roles. Client and server both recorded zero game sources or playing media.

## Checks

| Scope | Result | Evidence |
| --- | --- | --- |
| Startup | Pass | 51 systems ready including AdminAgent. TextChatService.StaffPanel was an enabled TextChatCommand with primary alias /staff. AutocompleteVisible and DeliverMessage were false on both sides. No panel appeared on join. |
| AC1 server tests | Pass for tested cases | Studio QA.runTests passed StaffCommand 4, AdminCommands 2, Rbac 5, PetReg 6, Suspicion 31. The Suspicion source scan skipped with “source scan runs offline (Lune)”. The Lune run below passed all 49, including the source scan. |
| AC2 non-staff | Partial | A separate StaffCommand.new service in memory used synthetic negative IDs for the actor and target. No-role open and kick-preview requests returned nil. No client panel appeared, no charge, action or filter ran. This was a server fixture, not a second connected player. |
| AC2 owner and controls | Partial | The local mock called the real StaffCommand remote to open. VirtualInput clicked View for the owner's summary, cycled through the 11 options, selected announce and clicked Preview. The private reply showed Confirm. Reset cleared the reason and pending UI twice. Close hid it. Only summary appeared in the mock audit, queued then applied. No announcement was confirmed. No typed chat requests were transmitted. |
| AC3 published moderation | Untested | No real kick, ban, moderation action, remote role change or public server activity. |
| AC4 desktop | Pass for the inspected layout | The 576 × 456 console was centered inside a 1967 × 1124 client viewport. All direct controls stayed inside the console. Minimum pairwise button gap was 12 px. Every button fit. The 48-character preview is [captured here](preview.png). |
| AC4 role menus | Pass in fixtures | A temporary StaffCommand service generated each role's actual open reply. These went only to the scratch guest via FireClient. VirtualInput cycled the real panel until the first command returned. Helper 3, Moderator 7 and Admin 11 exactly matched their server replies. The separate fixture allowed a kick **preview** for Moderator and Admin only. No role assignment and no action execution occurred. |
| AC5 | Open | Independent test-coverage review is separate. |

**Field limit.** To reproduce, enter eight repetitions of “Testing the reason here. ” in the reason field and click Preview. At 200 characters the unwrapped text measured 1250 px inside a 544 px single-line field. TextFits was false in the input. The confirmation text wrapped and fit the 158 px activity area. No truncation of the submitted preview was observed.

**Diagnostics.** The asset 203785492 type mismatch occurred on both sides. Suspicion, KillSwitch and LiveOps reported ConfigService unavailable in this local environment. No startup failure was observed. The test scanned the actual GUI hierarchy for sizes, text and widget visibility. [Measurements and suite results](results.json) omit local account names, identifiers and confirmation tokens.

Offline verification in the QA worktree used `lune run tools/sim/run_specs.luau Suspicion.spec StaffCommand.spec Rbac.spec AdminCommands.spec PetReg.spec` through the shared context-economy runner. Exit 0 with 49 passed, 0 failed, 0 skipped. No gameplay source changes.
