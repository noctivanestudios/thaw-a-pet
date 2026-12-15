# SAFE-03 suspicion signals and score: brief for the Codex test review

Owner rule: the implementing agent wrote these tests and must not trust them. Judge whether they can pass while
the feature is wrong. Branch `feat/safe-03` (from integration-10 at 59e9209, SAFE-01 and SAFE-05 merged). Spec:
`design/GAME_SPEC.md` §4 Security "Detection" (rev 166; rev 169 adds the hard signal `item.drift`),
`design/features.json` SAFE-03 AC1–AC4, `docs/notes/ANTICHEAT-RBAC-166.md` §4.1. Findings go to
`docs/reviews/<date>-codex-tests-SAFE-03.md` (AC4).

## Code under test

- `src/server/Config/Security.luau` (server only, never replicated): taxonomy (15 signals), weights, caps per
  rolling 10 min, half-life, tiers, restrict rule, lag rules, detector thresholds, store keys, tunable bounds.
- `src/server/Logic/SuspicionLogic.luau` (pure): `tune` (all-or-nothing validation of `security_tuning`),
  `add` (refusals, lag rules, decay, caps, cases, tier, ban-wave candidate), `score`, `categories`, `sessions`,
  `tierOf`, `read` (sanitising, keeps other features' fields), `rebase` (merge inside UpdateAsync),
  `reviewAdd`, detectors `fromRefusal`, `burst`, `excess`, `teleport`, `reach`.
- `src/server/Systems/Suspicion.luau`: per-player state, Studio memory mode vs store mode, writes (crossing,
  hard signal, leave when moved by 5 or more, at most one per 60 s), review list, ConfigService watch, QA
  command `suspicion`, source functions wired to hooks.
- Hooks added to existing systems (one listener list each): `Net/Guard.onRateWindow`, `Movement.onSampled`
  and `Movement.sincePlaced` (+ `Movement.env.clock`, Studio-gated), `Ice.onCorrection` (with the beam seconds a
  scaled report claimed past the bank; `TraceLogic.replay` returns the claimed total), `Catch.onReach`,
  `Trade.onAnomaly`. `Data/Stores` names `ThawPet_<ch>_Security_v1`; `init.server` starts the system.

## Tests

| Spec | Where | What |
|---|---|---|
| `tests/Suspicion.spec.luau` (25) | offline (+ Studio) | AC1 taxonomy/weights/caps both directions, rolling 600 s boundary, 7-day half-life, tiers at 19/20, 49/50, 99.99/100, restrict needs 2 categories and 2 sessions (each alone fails), hard alone = review + case never restrict, 20-case limit, tuning valid/invalid (19 invalid shapes), last valid kept and logged, NaN/negative/fractional/unknown refused with the record unchanged, lag-rule boundaries (0.35/0.36 s, 9.99/10 s, hitch, lagged), lag rules only for move/thaw, detectors at thresholds, each source to its signal, record ≤ 8 KB, review list, rebase merge. AC2 30-minute honest replays on all 6 `LagModel.PROFILES` + Studio with 2 s stalls; stale/error/paused/trust None compared with a quiet run; excused jumps vs the same jump counted; positive controls (2× speed, 2× beam, flood, hover). AC3 offline: Studio memory mode, caps in 5 minutes = 22 (watch), writes on crossing/hard/leave, 60 s gap, leave at 5 not 4, failed read/write merge, queued signals keep their times, wiring scan |
| `tests/SuspicionReplay.luau` | helper | simulates the client and the server sources: 30 Hz position reports through `LagModel` links, Movement samples and R21 checks, TraceUpdate token bucket with rate windows, beam bank and scaled corrections, drift cascades after refused reports, catch reach ticks with ledge falls and hover, refusals |
| `tests/SuspicionEngine.spec.luau` (6) | Studio, 2 players | live ping and DeviceTrustLevel reads, a real server hitch, spawn grace after a real respawn and after server moves but not corrections, stale/error/paused/rate through the real Guard add nothing while forge/args score, 5 minutes honest walking through `Movement.check` = 0, AC3 in Studio mode and with a test store port (caps, crossing and leave writes, 60 s gap, review list, next session reads the record, no kick) |

Run: `lune run tools/sim/run_specs.luau --dom Suspicion.spec` (25 pass, about 3 s).
Studio: `ServerStorage.QA:Invoke("runTests", nil, "SuspicionEngine")` with Test > Clients and Servers, 2 players.
Not run yet (no Studio in this task).

## Anti-vacuity measures

- Expectations are literals from the spec (signal ids, categories, weights, caps, 20/50/100, 7 days, 0.35 s,
  10 s, 0.25 s, 60 s, 5 points, 500, 30 days), never read back from `Config/Security`.
- Every cap is checked past the cap and again at 599 s (0) and 600 s (weight) of the rolling window.
- Honest replays assert the sources really ran (samples > 8000, reports > 10000) and that Movement made 0
  returns and Guard opened 0 rate windows, besides score < 20 and no move/thaw/flood/catch points.
- The stale/error/trust test compares a run with 1,200 stale, 300 error and 300 paused refusals and trust
  `None` against the same session without them: same score and same counts.
- Each lag-rule exclusion has a positive control: the same jump outside the lag rules is counted, and the
  doubled beam scores without the high ping.
- Store tests assert the stored record field by field (rev, counts, cases, tier) and the write count per step.

## Mutation check (run 2026-12-10, each reverted; `C:/Noctivane/Sandbox/thaw-a-pet/safe03-mut/mutate.py`)

All 26 mutations make `Suspicion.spec` fail (log `safe03-mut/final.log`).

| # | Mutation | Failing tests |
|---|---|---|
| M1 | `net.forge` weight 4 → 3 | 12 |
| M2 | `net.args` cap 5 → 6 | 3 |
| M3 | half-life 7 → 14 days | 3 |
| M4 | cap window keeps an entry exactly 600 s old | 1 |
| M5 | restrict ignores the 2-category rule | 2 |
| M6 | restrict ignores the 2-session rule | 1 |
| M7 | a hard signal opens no case | 6 |
| M8 | ping limit exclusive (0.35 s excused) | 1 |
| M9 | spawn grace removed | 2 |
| M10 | server hitch ignored | 2 |
| M11 | stale refusals scored as `net.args` | 5 |
| M12 | negative counts accepted | 1 |
| M13 | invalid tuning resets to the defaults (last valid lost) | 1 |
| M14 | tuning lets a hard signal weigh under review | 1 |
| M15 | one-write-per-60 s rule dropped | 2 |
| M16 | leave write needs more than 5 points | 1 |
| M17 | Studio mode runs the effects | 1 |
| M18 | teleport factor 4 → 3 | 1 |
| M19 | `thaw.replay` at 30 corrections, not more than 30 | 1 |
| M20 | R13 zone returns counted as `move.return` | 1 |
| M21 | a write overwrites the stored record (no merge) | 2 |
| M22 | decay runs backwards on an older clock | 1 |
| M23 | review list keeps duplicates of a player | 1 |
| M24 | a high ping reading is not held 5 s | 1 |
| M25 | `net.flood` after 2 rate windows, not 3 | 1 |
| M26 | `thaw.rate` at exactly 6 s of excess | 1 |

## Interpretations to judge (spec conflicts, recorded in the report)

1. `thaw.replay`: the spec says "more than 30 trace replay refusals in 60 s", but trace refusals are class
   `stale`, and AC2 says stale never scores. Built as more than 30 replay corrections (`Ice` reasons `scaled`,
   `drift`) in 60 s, under the lag rules.
2. `thaw.rate`: "melt progress faster than the beam maximum" built as beam seconds a report claimed past the
   bank, more than 6 s within 60 s.
3. `move.teleport`: "one sample over 4× its budget" = over 4 × (`MoveLogic.cap(walk)` + the sample's refill).
4. `catch.reach`: no client catch remote exists; built as 3 s in a row in net range with no ground within
   reach below the owner (the hover cheat), from the ring tick.
5. AC3 arithmetic: with the spec's weights, forge (cap 12) and returns (cap 10) give 22 in 5 minutes, which
   is watch, not review. The specs assert 22/watch with the spec numbers, then use a test tuning (review 20)
   to exercise the review crossing, the review list and the writes.
6. `item.drift` (rev 169) is put in category `econ` (not stated).
7. Restrict counts a category while its decayed points are ≥ 0.5 and a session for 14 days after its newest
   scored signal (not stated). `AUTO_RESTRICT` defaults to false (note §13 risk 8); the tier and the ban-wave
   candidate are recorded either way; the trade restriction and freeze are hooks for SAFE-06/SAFE-10.

## Known gaps (please judge)

1. The honest-play AC2 replay is a model (`SuspicionReplay`), not the real Ice/Catch/Movement code; the real
   Movement and Guard paths are exercised only in `SuspicionEngine.spec` (not run yet).
2. The wiring test is a source scan (hook registration strings and listener loops), not behaviour offline.
3. `ConfigService` (`GetConfigAsync`, `UpdateAvailable` → `Refresh`) and the real DataStore port are not run
   offline; fake/memory ports stand in. The live 60 s gap relies on the 1 s step loop.
4. Engine spec drives 5 minutes on a fake clock without yielding; a real-time multi-client session at 2× speed
   is not automated.
5. Ping lag hold is read per signal and once per step; a ping spike between steps shorter than 1 s may be
   missed (the 5 s hold covers the reports after it).
