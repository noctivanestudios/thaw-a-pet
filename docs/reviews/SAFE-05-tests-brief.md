# SAFE-05 kill switches: brief for the Codex test review

Owner rule: the implementing agent wrote these tests and must not trust them. Judge whether they can pass while
the feature is wrong. Branch `feat/safe-05` (from integration-10 at b92188d). Spec: `design/GAME_SPEC.md` §4
Security "Containment: kill switches" (rev 166), `design/features.json` SAFE-05 AC1–AC4,
`docs/notes/ANTICHEAT-RBAC-166.md` §5.1. Rev 168 removed the daily reward, so `daily` / `src.Daily` are not built.

## Code under test

- `src/shared/Config/KillSwitches.luau`: switch list, income map, keys, timings.
- `src/shared/Logic/KillLogic.luau` (pure): read, readConfig, effective (config OR record), entryOn (JobId scope,
  untilAt), validate / apply (writes), refusal (fail-closed `starting`, `paused`), withholds (income).
- `src/server/Data/KillStore.luau`: writer (DataStore record, then MemoryStore mirror, then ping).
- `src/server/Systems/KillSwitch.luau`: per-server reads (mirror 10 s, record 60–80 s, ping 0.5–3 s, config until
  loaded), state, `refusal(id)`, `withholds(source)`, `onChanged`, read generation guard.
- Gates: `Systems/Trade` (invite, accept, offer, ready, confirm, commit re-check, `pauseAll`), `Systems/Pets`
  (release, evolve), `Systems/PetNames` (rename), `Systems/Purchases` (prompt only), `Systems/VipDaily` (claim),
  `Systems/Wallet` (withheld income), `Data/JournalLogic` (`wh`), `init.server` (start, `kill` ping).
- Admin place: `admin/server/Writer.luau` `kinds.kill`, `Reader.kill`, `AdminApp` tab.

## Tests

| Spec | Where | What |
|---|---|---|
| `tests/KillSwitch.spec.luau` (14) | offline + Studio | AC1 rules with literal expectations; writer order and failures; journal `wh`; server state with fake stores and a fake clock (AC3 fail-closed, holds, first read, 10 s mirror path without MessagingService, ping path, JobId, untilAt, rev never back, stale reads after reset, one notice) |
| `tests/KillSwitchGates.spec.luau` (4) | offline only (reads sources with `@lune/fs`; skips in Studio) | each gate names its own switch, returns at once and comes before the work; commit re-check order; receipts, spending, catching never gated; boot wiring |
| `tests/KillSwitchEngine.spec.luau` (4) | Studio, 2 players | AC2 through `Guard.dispatch`: each switch refuses its remote with exactly one `paused` reject and the work does not happen; trade window closes with nothing moved; `starting` before any read while income pays; a paused source pays 0, journal `wh`, one notice, Coin Pack receipt still granted |

Run: `lune run tools/sim/run_specs.luau KillSwitch.spec KillSwitchGates.spec` (18 pass offline).
Studio: `ServerStorage.QA:Invoke("runTests", nil, "KillSwitchEngine")` with Test > Clients and Servers, 2 players.
Not run yet.

## Anti-vacuity measures

- Expectations are literals from the spec (ids, fail-closed set, income map, keys, 10 s, 45 days), never read
  back from `Config/KillSwitches`; the id set is checked in both directions (count and membership).
- Fail-closed tests first assert every read was attempted and failed (`calls`, `failures`), then the refusal.
- The 10 s propagation test asserts the switch arrives at exactly tick 10, the mirror was read once more and
  the record was not read (so the DataStore poll did not deliver it). The ping test fails the mirror and
  asserts one extra record read.
- Gate scan: exactly one refusal per path, the `local paused = ...; if paused then return false, paused` shape,
  and the gate before a named work call.
- Engine spec: each switch on alone refuses only its path; every other switch on does not refuse it; release
  really releases once its switch is off.

## Mutation check (run 2026-12-10, each reverted; `C:/Noctivane/Sandbox/thaw-a-pet/safe05-mut/mutate.py`)

| # | Mutation | Result |
|---|---|---|
| M1 | fail-closed rule off (`KillLogic.refusal` never `starting`) | 4 tests fail |
| M2 | mirror polled at the record cadence (propagation) | 4 fail |
| M3 | `kill` ping ignored (propagation) | 2 fail |
| M4 | release gate names `evolve` (mapping) | 1 fails (Gates) |
| M5 | income `Catch` mapped to `src.Comet` (mapping) | 3 fail |
| M6 | a missing mirror value counts as the first read | 1 fails |
| M7 | trade commit re-check removed | 1 fails (Gates) |
| M8 | `Wallet.add` pays a paused source | 1 fails (Gates) |
| M9 | JobId scope ignored | 2 fail |
| M10 | `untilAt` ignored | 2 fail |
| M11 | stale read after a reset applied (generation guard off) | 1 fails |
| M12 | CoinPack / receipts write refusal dropped | 2 fail |

## Known gaps (please judge)

1. The gate scan is textual: it proves shape and order in the source, not behaviour. Behaviour of the gates
   is only covered by `KillSwitchEngine.spec`, which has not run (needs Studio with 2 players).
2. `Trade.pauseAll` (window closing) and the `commit` re-check run only in the engine spec; offline they are
   checked by text.
3. `ConfigService` (`UpdateAvailable` → `Refresh`) and the real MemoryStore / MessagingService paths are not
   exercised offline: fake ports stand in. AC4 (published two-server check, admin audit) is manual.
4. The admin tab (`AdminApp`, `Writer.kill`, `Reader.kill`) has no automated test beyond `tools/admin-check.mjs`
   (format, lint, types, compile, Rojo build).
5. Reward toasts show the computed amount while the source is withheld (documented limitation); no test
   asserts the toast.
6. Mechanic switches without a path yet (`tradeVouchers`, `voucherUse`, `staffInGame`) are only checked to
   exist and to have no gate.
