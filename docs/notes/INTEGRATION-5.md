# Integration pass 5 (2026-12-06, offline, no Studio)

Branch `worktree-agent-a222248d8220f69a5`, from main 71c86e1 (Integration 4 + owner docs + rev 123 + the
mode selector cherry-pick 0c95670). Main moved to 0e04ca6 (owner choice for zones 7-8 runners) during the
pass; the runner branch had merged it. Main's next commit 95a547a (LESSONS only) was merged at the end, so
main can fast-forward to this branch.
Decisions: `design/DECISIONS.md` "Integration 5".

## Merges (`git merge --no-ff`, in order)

| # | Branch (tip) | Spec | Conflicts and resolution |
|---|---|---|---|
| 1 | Beam and modes `worktree-agent-a47f1312df4a9c0ce` (5c718c6) | rev 121 | GAME_SPEC: the branch carried main's first rev 123 paragraph (0.35 s, new species only); main's later rev 123 (0.6 s on every card, Net note, no heater opens note, reach slack) kept, rev 121 placed before it. DECISIONS unioned. Its ee1c206 (mode selector) is main's 0c95670 (cherry-pick): identical change, git kept one copy, no conflict. |
| 2 | Achievements UI + Style `worktree-agent-a173817230a8943f7` (e4e9aef) | rev 117 | `features.json` counter: 123 kept. GAME_SPEC: revision 117 auto-merged after 123 and was moved between 114 and 121; header 117 -> 123. DECISIONS, PROGRESS, LESSONS unioned. UiText keys unchanged (`UiText.huddles`, `UiText.panel.Huddles` only had a comment edit), so the later "Huddle" -> "Synergy" rename (rev 115) merges on the same keys. |
| 3 | Variants visual only `worktree-agent-a4997c51ed77f07a0` (10dd21d) | rev 122 | Header and counter: 123 kept; revision 122 between 121 and 123. `design/ACHIEVEMENTS.md` Pine rows: rev 122's 320K Coins with rev 117's `pine.od` text (listed once the Forge is unlocked). `tests/Achievements.spec`: ACH-02 froze the carried note Coins per zone at the old prices (removed `Config/Notes`); `ZONE_COINS` now holds the rev 122 values (26, 540, 13K, 320K, 13M, 360M, 9.6B, 290B = `AchievementLogic.coins`, 2 % of the next unlock) and rev 122's three spot checks stay. `tests/Upgrades.spec` heater card: rev 123's empty note with rev 122's "Need 600 more". Docs unioned. |
| 4 | Runner steering `worktree-agent-ae758e43bdf716d1f` (819b42c) | none | DECISIONS, PROGRESS, LESSONS unioned. Code (`CatchLogic.steer` owner lead, turn memory) merged clean. |

After every merge: duplicate top-level function scan over `src`, `world`, `tests`, `tools` (0), revision
line order check, `node tools/rbx-check.mjs` (PASS) and the specs of the features involved (merge 1: Beam,
Power, TracePath 70/0; merge 2: Achievements, AchievementsUi, Style, Titles, Ui, HeatHud, Huddles, Beam,
Power, TracePath, Data 141/0/3 skipped; merge 3: the same achievement specs with Upgrades, Economy, Soc02,
Exhibit, PetsPanel 93/1/8, the one failure `Exhibit.spec` failing to load offline (HttpService), which is
in the DOM baseline). `economy_sim --check` after merge 3: PASSED with no refit (no window moved).

Also fixed: `docs/notes/ACH-02.md` Studio step 5 expected "+30 Coins"; at rev 122 prices the Birch note
pays 26.

## Spec revisions

GAME_SPEC header and `features.json` `spec_revision`: 123. Revision lines 117, 121, 122 and 123 each once,
in numeric order after 114. Not in this pass (other branches or reserved): 115 owner look fixes (seams,
Synergy naming), 116 unused (the runners took no revision), 118 tool stats OVH-03, 119 secrets SEC-01/02,
120 gamepad PAD-02, 124 Heat access, 125 thaw feel.

`game-plan validate`: ok, 98 features, 0 warnings. `game-plan guard --base 9509a22` (main before the
counter passed 117; `spec_revision` 114 there, the commit before rev 123's 89cb6a7): ok, 114 -> 123. That
guard first failed on `UPG-01: requirements changed but it is still "done" on old evidence`: main's rev 123
restated UPG-01-AC1 (the heater card has no opens note) and kept UPG-01 done. Re-verified offline: the
UPG-01-AC1 and heater-card cases of `tests/Upgrades.spec` pass in the full DOM run, recorded with
`game-plan done UPG-01 --evidence "UPG-01-AC1=..."` (7 evidence entries). `guard --base 71c86e1` (main,
counter already 123) reports CNT-02, ECO-03, OVH-02 "changed without a bump": expected, the lower reserved
revisions 117, 121 and 122 cannot raise a counter main already moved past (LESSONS 2026-12-04).

## Final gate (`build/int5/merge-gate.sh int5-final`, a copy of `Sandbox/thaw-a-pet/merge-gate.sh` with this worktree's `cd`, on 75d007d; later commits are docs and the plan's evidence only)

- rbx-check: PASS (format ok, 0 lint/type errors and warnings, rojo build ok).
- `game-plan validate`: ok, 98 features, 0 warnings.
- trace_sim `--check`: PASS, every gate.
- catch_sim `--runs 30 --check`: FAILED on exactly the runner branch's five known CAT-03-AC9 cells, same
  values (`build/int5/catch-final.txt`): direct zone 7 46 % of chases loop (limit 40 %), slow zone 7 0.70
  block orbits / min (0.5), cut zone 7 85 % (70 %), cut zone 8 81 % (70 %), cut zone 8 4.00 owner orbits /
  min (2). No new cell; the catch-time gates pass.
- economy_sim `--check`: PASSED (also after merge 3, before the runner merge). `docs/ECONOMY_SIM.md`
  regenerated once at the end (`--check --md`): byte-identical to the variants branch's committed report,
  so no diff (the other merges change no economy input).
- economy_model: 32 pass, 0 fail.
- DOM specs (`--dom`, every spec): 820 passed, 38 failed, 128 skipped; new vs
  `dom-baseline-625f26a.txt`: only the two known `PetBuilder.spec` edge-contact failures. Integration 4
  had 806 / 38 / 127: +14 passing (10 of them ACH-02 / STY-01's, per its notes; the rest new cases of revs 121-123), +1 skipped
  (Style engine case, needs Play).

Gate PASS except the five known CAT-03-AC9 cells (owner chose option 2, not built yet).

## Open after this pass

- **Zones 7-8 runners:** the owner chose option 2 (faster pets in a doubled chase space,
  `design/owner-input/2026-12-05-runners-z78.md`, main 0e04ca6); not built. The five CAT-03-AC9 cells
  above stay failing until then.
- **Stale counts (from Integration 4), next spec revision:** ACH-01-AC1 "50 titles" / "53 tiers",
  ACH-01-AC2 "46 titles", GAME_SPEC §3 Counts "53 tiers" (code: 51 titles, 54 tiers).
- **ACH-02 / STY-01 open (`docs/notes/ACH-02.md`):** pen decor models (STY-01-AC1, needs `world/`), pulse
  and sparkle beam styles (STY-01-AC3), the Secrets segment waits for SEC-01.
- **Rev 122 owner questions** (`design/DECISIONS.md` "spec revision 122"): any non-income perk for rare
  looks; cheaper zones and heaters vs a slower game. When OVH-03 (tool rows) merges, re-run
  `economy_sim --check`; if a window moves, `node tools/sim/economy_refit.mjs --match <main before both>`.

## Studio checklist index, batch A (one Rojo sync of this branch)

Integration 4's index (`docs/notes/INTEGRATION-4.md` "Studio checklist index, batch A") still applies; add:

1. **Full suite** on a fresh Play: new or changed specs `AchievementsUi`, `Style` (engine case
   STY-01-AC2 needs Play), `Achievements`, `Upgrades`, `Economy`, `Beam`, `Power`, `TracePath`.
2. **Beam and modes** (rev 121): `docs/notes/BEAM-MODES.md` "Studio checklist" (blink per mode, `[input]
   Thaw` once per press, gaps on fresh blocks entered by F, selector on 667 x 375 and desktop with 2 and 3
   modes, Small blocks in zones 1, 2, 5).
3. **Achievements panel and Style** (rev 117): `docs/notes/ACH-02.md` "Studio checklist" steps 1-13
   (two clients for step 11; screenshots to an opus visual-review subagent).
4. **Variants visual only** (rev 122): `docs/notes/VARIANT-VISUAL.md` "Studio checklist" (Normal and
   Golden Pebbleback equal "+x/s"; Amber sign 1,300, Thermal Blaster 600).
5. **Rev 123** (`design/DECISIONS.md` "Spec revision 123"; no notes file): no yellow chevron while a pet
   runs; every reveal card's pet still until 0.6 s, then eases into its turn; Upgrades Net note "catch ring
   +x% -> +y% faster", Heater card without an opens note; a click on a block on arrival at Speed 28 is
   taken (no `ThawRejected too far`, no camera bounce).
6. **Runners** (`docs/notes/RUNNER-LOOPS.md` "Studio checklist, zones 7-8", steps 1-6): owner lead above
   40 studs/s, turning at the leash edge, no orbit while cutting (the open cell's clip for the owner).
