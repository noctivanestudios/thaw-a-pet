# RBAC-03 AC1 | Staff command handler

Reviewed on 2026-12-13 against `22a6b223` in the isolated `qa/rbac-352` worktree.

## Reproduce

Run from the repository root with the pinned tools.

```sh
lune run tools/sim/run_specs.luau --dom StaffCommand.spec Rbac.spec AdminCommands.spec
node tools/rbx-check.mjs tests/StaffCommand.spec.luau
```

The focused run passed 28 tests with zero failures or skips. This includes 14 new cases in `tests/StaffCommand.spec.luau`. The path-limited check passed the security audit, formatting, lint, types, compilation and Rojo build. The initial Selene check flagged a missing assertion message. The corrected run had zero errors and warnings.

## Coverage

The matrix calls the real server handler, parser, permission checks and hourly charge logic. Synthetic roles and sessions feed an in-memory store. The filter, audit sink and execution callback are local doubles. Expected permissions come from the staff matrix in section 9.2 of `docs/notes/ANTICHEAT-RBAC-166.md`.

Four roles exercise 11 commands in 14 forms, including separate pet and account freeze and release requests. The 56 role and command combinations produce 41 permitted effects and 15 lower-role denials. Each successful write needs a fresh confirmation. The tests compare the queued and applied audit IDs and filtered reasons, and inspect the captured target, freeze operation, switch scope and ban duration where applicable.

| Denial checked | Calls |
|---|---:|
| Staff commands paused | 56 |
| Malformed or unexpected argument | 56 |
| Lower role | 15 |
| Self, peer, higher role or invalid target | 72 |
| Foreign, expired at 60 seconds or replayed token | 90 |
| **Total** | **289** |

Each denial must add a refusal audit with the returned reason and leave the effect count unchanged. The Owner rows use a second simulated Owner for peer checks and an invalid zero target in the higher-role slot. The existing cap test covers the first excess Helper, Moderator and Admin writes.

## Limits

This check covers the command forms on the named base revision. Rerun after integration and add cases for any new argument forms. No Studio or published services were used. AC2 still needs typed chat privacy and confirmation across clients. AC3 needs published-dev effects, audit delivery and revocation. Desktop panel layout under AC4 was outside this run.
