# Integration pass 4 (2026-12-05, offline, no Studio)

Branch `worktree-agent-a464dc66c6718d13b`, from main 08c990b (= f654756: Cracks rev 105, overheat design
106, power modes 109, achievements design 111, plus owner docs). Main can fast-forward to this branch.
Decisions: `design/DECISIONS.md` "Integration 4".

## Merges (`git merge --no-ff`, in order)

| # | Branch (tip) | Spec | Conflicts and resolution |
|---|---|---|---|
| 1 | Integration 3 `worktree-agent-ae0e5558b9d042aeb` (c6e9981) | rev 100, 101, 103 | `init.server`, `Systems/Ice`: main's Vents and Power kept (Overdrive removed in rev 109 wins), Integration 3's BeamRelay require, start and `publish` added; Overdrive lines dropped. GAME_SPEC Upgrades line: Boots 0–48 (rev 100) with main's "Overheat Limit". PROGRESS unioned. |
| 2 | HUD `worktree-agent-a271ac7e3987149e4` (8806259) | rev 107 | Docs only. Header and `spec_revision` 111; revision 107 before 109; R28, the Field Notes line and the rail line keep rev 111's achievements text (it already says "no count badge, owner rev 107"); the §8 HUD line takes rev 107's sizes and the Fire HD 10 line with rev 111's Achievements button; ZON-03 keeps rev 111's restatement. |
| 3 | Overheat part A `worktree-agent-a43186dcc4a33786e` (ee53888) | rev 114 | `init.server`: BeamRelay and Overheat both required and started. `Systems/Ice` TraceUpdate: `Power.beamTime(…, mode)`, then `BeamRelay.publish`, then the overheat end. |
| 4 | Achievements core `worktree-agent-ad356bffad103ec69` (ca51719) | ACH-01 (rev 111) | `Analytics`: ThawOverheat/ThawHeat and AchievementDone/SecretStep/StyleSnapshot. `economy_model.test`: the rev 100 Speed test and the notes-waiting test reading `Config/Achievements`. `tests/Notes.spec` stays deleted (HUD's rev 107 edits in it drop; `Ui.spec` still checks the Notes icon box and rail lists). Hook: `Achievements.MECHANICS.overdrive = true` (part A calls `Power.burst`). `NotesController` still runs on `state.notes`. |
| 5 | Comets `worktree-agent-a24f9597137f92864` (9ae4202) | rev 110 | `AlbumLogic`: one `chanceLine(c, cond?)` with the comet wording and Starfall chance (the rev 110 copy dropped, else a silent duplicate). `Titles`, `UiText`, `Data.spec`: both blocks. GAME_SPEC: revision 110 between 109 and 111, Policy line and §12 analytics keep both. Rev 110 x rev 111: Starstruck is the third tier of `gen.comets`; `Achievements.spec` and `Titles.spec` counts 51 titles, 54 tiers, 47 non-secret titles. |
| 6 | Clouds `worktree-agent-af06307f62cf6c0ba` (a0fb39e) | rev 108 | Docs only: revision 108 between 107 and 109. |
| 7 | 16 players `worktree-agent-a0d7abb2d9f650c06` (2cc6e38) | rev 112 | Header and `spec_revision` 114; revision 112 auto-merged after 114 and was moved before it; ARCHITECTURE keeps both new rows. |

Docs were unioned with `resolve-union.py` (DECISIONS, LESSONS, PROGRESS); `docs/ECONOMY_SIM.md` was
regenerated at the end (`node tools/sim/economy_sim.mjs --check --md docs/ECONOMY_SIM.md`), so its crowd
section shows 1, 8, 16 and 20 players. After every merge: a scan for duplicate top-level function
definitions in `src`, `world`, `tests`, `tools` (none), `node tools/rbx-check.mjs` (PASS) and the specs of
the features involved (no failures outside the DOM baseline).

## Spec revisions

GAME_SPEC header and `features.json` `spec_revision`: 114. Revision lines 100, 101, 102, 103, 104, 105,
106, 107, 108, 109, 110, 111, 112 and 114, each once, in numeric order. Revision 113 is in none of the
seven branches (reserved for a parallel agent). `game-plan validate`: ok, 98 features.
`game-plan guard --base bfee1f4` (main before the counter passed 100; spec_revision 99 there): ok, 99 ->
114. `guard --base main`: ok, 111 -> 114.

## Open after this pass

- **CAT-03-AC9 runner-loop gate, zones 7-8** (owner chose faster runners there,
  `design/owner-input/2026-12-05-runners-z78.md`; a separate agent fixes it next): numbers below.
- **Counts stale by one** until the next spec revision: ACH-01-AC1 "50 titles", ACH-01-AC2 "46 titles",
  GAME_SPEC §3 Counts "53 tiers", `design/ACHIEVEMENTS.md` counts and row 12 (Starstruck now a tier).
- **Achievement readers not built:** `MECHANICS.overheat` (catch-flag `peak`, OVH-01) and
  `MECHANICS.modes` (catch-flag `mode`, OVH-02) stay false; `amber.calm`, `amber.low`, `pine.od` hidden.
- **No achievement toast** until ACH-02 handles `Notify("achievement")` (expected, ACH-01 notes).
- Comet sounds `comet_impact` / `comet_whoosh` unverified (silent until proven in Studio).
- **This file is uncommitted** if the branch tip is 674e576: the session's shell stopped running commands
  (the env file grew past the Windows command limit) after the gate started. Commit it with
  `git add docs/notes/INTEGRATION-4.md && git commit -m "docs(integration): Integration 4 notes and gate"`.

## Studio checklist index, batch A (one Rojo sync of this branch)

Run in this order; each item's notes file has the exact steps, devices and evidence lines.

1. **Full suite** (`QA:Invoke("runTests")`) on a fresh Play: `Rar01.spec` first (AC3 reads the
   server-start fill). Expected deletions, not regressions: `Notes.spec`, `NotesEngine.spec`,
   `Overdrive.spec`, `OverdriveEngine.spec`. New engine specs: `TopSpeedGate`, `AchievementsEngine`,
   `OverheatEngine` (2 tests need 2+ players), `PowerEngine`, `Soc02` (rev 110 fall), `Aud01Engine`
   (3 clients), `CoThawEngine`.
2. **Solo checklists** (desktop 1080p and the 667x375 phone):
   - `docs/notes/INTEGRATION-3.md` (top Speed at a frost barrier, twinkle beside the viewport)
   - `docs/notes/ECO-01.md` (walk times) and `docs/notes/UPG-01.md` (UPG-01-AC4 card texts)
   - `docs/notes/FIXES-R4.md`, `docs/notes/FIXES-R5.md`, `docs/notes/QA-FIXES-2026-12-05.md`
   - `docs/notes/RUNNER-LOOPS.md` (zones 1-6; zones 7-8 after the runner fix)
   - `docs/notes/CRACKS-WIDE.md` (rev 105) and `docs/notes/OVH-02.md` (power modes, jump hidden in focus)
   - `docs/notes/HUD-HEAT-NOTES.md` (Heat pill = Coins size, no Notes badge, " | ")
   - `docs/notes/CLOUDS-2026-12-05.md` (fixed cameras, two layers)
   - `docs/notes/ACH-01.md` (AchievementsEngine, ZON-03-AC2 by hand, old Notes panel still opens)
   - `docs/notes/COMET-PRIZE.md` (fall and impact, Starfall, prove `comet_impact` / `comet_whoosh`)
   - `docs/notes/PLAYERS-16.md` steps 1-3 (16 pens, fixed cameras, SpatialAudit)
   - round 5 leftovers: `docs/notes/PET-LIKENESS.md` states, `docs/notes/WTH-02.md` per weather
3. **Multiplayer** (Local Server, as many clients as the machine runs): `docs/notes/PLAYERS-16.md`
   step 0 (dev place Max Players 16) and steps 4-5; `docs/notes/WISHLIST.md` (3 clients);
   `docs/notes/AUD-01.md` (other beams); `docs/notes/ZON-07.md`, `docs/notes/COR-01.md`,
   `docs/notes/SOC-02.md` and `docs/notes/COMET-PRIZE.md` step 3 (two clients see one fall);
   `docs/notes/TTL-01.md` tags, `docs/notes/TRD-01.md` / `docs/notes/TRD-02.md`, ICE-06 (its
   `design/features.json` ACs; no notes file).
4. **Batch B (not A):** `docs/notes/OVH-01.md` overheat matrix per zone and mode, cooldown with 2
   clients, co-thaw overheat with 3 clients.
5. **Owner session:** cracks feel with mouse and gamepad, listening tour (FEEL step 9).

## CAT-03-AC9 runner-loop gate (known, not fixed here)

`lune run tools/sim/catch_sim.luau --loops --check` on aac9d7c: check FAILED with exactly the cells
Integration 3 reported (rev 100 owner walk about twice the runner's speed in zones 7-8; the owner chose
faster runners there, `design/owner-input/2026-12-05-runners-z78.md`; the runner agent fixes it next):

| Cell | Limit | Now |
|---|---|---|
| close, zone 7 | 2.0 loops / min, 40 % of chases loop | 2.04, 44 % |
| cut, zone 7 | 6.0 loops / min, 70 %, 2 owner orbits / min | 6.37, 88 %, 3.11 |
| cut, zone 8 | 6.0 loops / min, 70 %, 2 owner orbits / min, 30 % at the edge | 7.01, 97 %, 2.98, 33 % |
| cut, zone 4 | 30 % at the edge | 30 % (just above; listed by Integration 3 too) |

## Final gate (`build/int4/merge-gate.sh`, a copy of `Sandbox/thaw-a-pet/merge-gate.sh` with this worktree's `cd`, on aac9d7c; the later commits are docs only)

- rbx-check: PASS (format ok, 0 lint/type errors, rojo build ok).
- `game-plan validate`: ok, 98 features, 0 warnings.
- trace_sim `--check`: PASS, every gate (overheat parity and chaos included).
- catch_sim `--runs 30 --check`: FAILED on the CAT-03-AC9 path cells above only (the same ten lines);
  the catch-time gates pass.
- economy_sim `--check`: PASSED; economy_model: 32 pass, 0 fail (coordinator, `build/int4/gate-rest.sh` on 674e576).
- DOM specs: 806 passed, 38 failed, 127 skipped; new vs baseline only the two known `PetBuilder.spec`
  edge-contact failures. Gate PASS except the known CAT-03-AC9 cells (runner agent, rev 116).
