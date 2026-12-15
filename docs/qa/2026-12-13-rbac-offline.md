# Staff workflow verification, 2026-12-13

Independent Astra review on isolated branch `qa/rbac-366b`. The base was `3b0a51b9`. I applied the coordinator's console audit fix `f153e51e` locally as `4e9814d3`. Test commits were `dc695cfb`, `fe4e4072`, `23058e3e` and `fe386d63`. The replicated-source audit fix and its test are in `14eae19d`. Evidence covers this combination only. No Studio, accounts, external services, live data, permissions or platform sanctions were used.

## Results by acceptance criterion

| Gate | Finding and scope |
| --- | --- |
| RBAC-01 AC1 | **Pass offline.** Rbac checks literal permissions on both surfaces. StaffCommand checks audited refusals on Helper warning 31, Moderator write 21 and Admin write 61. Rbac covers the rolling hour, duplicate requests, Moderator warning exemption and uncapped Owner. |
| RBAC-01 AC2 | **Pass offline.** StaffAdmin drives Handler and StaffKind through all 24 combinations of four acting roles, three target roles and grant or revoke. It checks revision, member, history, denial, paired audit phases and ping. Existing cases cover self, protected Owner, peers, stale revision, 100 members and 50 retained changes. |
| RBAC-01 AC3 | **Pass on test ports.** Rbac covers the cold outage, revoke during a read, successful refresh, and the 599/600 second expiry boundary. StaffAdmin links the writer to two caches, checks the durable revision at publish, and forces the next poll at 80 seconds after dropping a revoke. |
| RBAC-01 AC4 | **Pass.** The added scan covers both join sources under src/first. A separate build search checked server-only mappings and replicated content. |
| RBAC-01 AC5 | **Independent offline review complete** for the above scope. Both the incomplete matrix and missing source path now have regression checks. |
| RBAC-02 AC1 | **Partial.** Real Writer and Locked registrations match AdminGate.WRITES, including preview and commit functions. Every gate read resolves. The game and console fixtures assert persisted channel metadata. Two required console permissions still lack a registered command. No full schema-equivalence or all-command audit claim. |
| RBAC-02 AC2 | **Partial.** Writer's ban reaches the game immediately with delivery and at 20 seconds on a single-player sweep after message loss. The coins boost becomes active at 3 seconds or 80 seconds. These are virtual clocks with maximum jitter. Both ports are checked for data at publish. Roster polling is covered separately. The session kick and due wave paths are unresolved on this base. KillAdmin and the prior mock inbox checks are narrower than the complete two-mode delivery matrix for switches and freezes. |
| RBAC-02 AC3 | **Pass offline.** Both projects built. The game binary contained 682 scripts, 284 outside server containers, zero flagged nodes or references. All six expected server modules were under ServerScriptService. Source, Guard and callback checks found the StaffCommand and /staff paths. |
| RBAC-02 AC4 | **Open.** The queued audit regression is closed. AC1 and AC2 still need the missing operations and executable evidence. |
| RBAC-03 AC1 | **Pass on handler fixtures.** Eighteen forms of eleven registered commands run across four staff ranks. Paid and earned item hold and release now invoke the item logic. Confirming an older review after the quantity changes returns `review changed` and leaves the newer hold intact. |
| RBAC-03 AC2 | **Partial.** The actual AdminAgent chat callback, Guard, StaffCommand and AdminAudit ran against local transports. A nonmember got no reply, toast, audit or effect for either line. A Moderator saw exactly seven commands. A typed kick waited for confirmation and generated one filtered kick plus matching queued and applied rows in the target and feed logs. Two-client chat suppression remains unobserved. |
| RBAC-03 AC3 | **Unverified.** Requires the approved published development scenario with the three roles, actual effects, audit and revocation timing. |
| RBAC-03 AC4 | **Prior evidence only.** [R258](release-258/README.md) records 12 px gaps and role menus. At 200 characters the single-line input overflowed while the confirmation fit. This run made no visual assessment. |
| RBAC-03 AC5 | **Partial.** The offline role and confirmation matrix is covered. Typed chat privacy and published effects remain outside these fixtures. |

## Findings and reproduction

1. **P1, resolved on this branch.** Make the console audit callback return false during a staff grant. Before the fix StaffAdmin reported `expected nil, got table` because the grant proceeded despite the missing queued audit. After `f153e51e`, both false and missing acknowledgement return `audit unavailable` without charging, mutating the roster or pinging. The token is consumed. A separate adapter test fails the target write or the feed-only write, checks Staff.audit returns false and retries the same audit id without duplicate rows. This does not establish recovery for a failed terminal audit.
2. **P1, open on this base.** In admin/server/Writer.luau the kick commit only calls publish and returns `ping failed` on message loss. Systems/Bans sweeps bans only. Recheck the separate session-bound inbox implementation when integrated, including same-job rejoin and replay.
3. **P1, open on this base.** Compare the [staff matrix](../notes/ANTICHEAT-RBAC-166.md) with AdminGate.WRITES, AdminCommands.id, Writer and Locked.register. The wave worker in Data/SanctionWave checks permissions and cases, but no runtime caller schedules, runs or prunes waves. Test-port worker checks alone cannot show delivery, lease scheduling or execution in the absence of an admin. See [SAFE-10](../reviews/2026-12-13-codex-tests-SAFE-10.md). The Owner-only tune permission also has no console command. Systems/Suspicion reads and validates ConfigService security_tuning, which covers consumption only. Neither permission is part of the implemented Writer set used in the parity test.
4. **P2, resolved.** The old source path test missed both simulated role records because default.project.json maps src/first into ReplicatedFirst. The new Node assertion originally reported `actual: []`. Both fixtures now report their own file and line. No exposed role table was found in the built snapshot. This is a lexical and structural check, with no claim about every possible runtime-generated value.

## Reproduction

Run in the isolated worktree with the pinned tools and cached server packages. Long checks used the studio run-summarized.sh wrapper.

```sh
node --test tools/security-audit.test.mjs
node tools/security-audit.mjs --static
lune run tools/sim/run_specs.luau --dom Rbac.spec AdminGate.spec AdminCommands.spec StaffAdmin.spec StaffCommand.spec KillAdmin.spec KillSwitchGates.spec Sanctions.spec SanctionWave.spec
node tools/admin-check.mjs
node tools/rbx-check.mjs tests/StaffAdmin.spec.luau tests/StaffCommand.spec.luau tests/KillAdmin.spec.luau tests/KillSwitchGates.spec.luau tests/AdminCommands.spec.luau
rojo build default.project.json --output .rbac-366b-game.rbxl
lune run docs/qa/rbac-366b/place-scan.luau
```

Three Node tests passed. The static scan exited 0. The focused Lune run passed 75 with zero failures or skips. Both project checks passed format, lint, types, compile and Rojo build with no warnings. The scoped game check also ran the full offline security gate. [Build search](rbac-366b/place-scan.luau) returned zero unexpected nodes. The harness uses a mock filter and player transport. The ban fixture keeps one synthetic player on the list to exercise the sweep. It does not measure Roblox timing.

During test development the initial retry exhausted the two-request burst. The fixture now checks the consumed-token denial and advances three logical seconds to refill a slot. The text and QA callbacks now use explicit local doubles. Strict result annotations and mixed-payload typing were checked again after fixes.
