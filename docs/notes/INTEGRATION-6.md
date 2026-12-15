# Integration pass 6 (2026-12-06, offline, no Studio)

Branch `worktree-agent-abdb8c195ce308439`, from main 9f5f0e3 (Integration 5 5f5b83f + owner docs). Main
moved on with owner docs and coordinator notes only during the pass; merged twice (b057653 as cba13a7
before the gate, 0ce01b2 as f4e2ee3 after it, docs only), so main can fast-forward to this branch. Decisions: `design/DECISIONS.md` "Integration 6".

## Merges (`git merge --no-ff`, in order)

| # | Branch (tip) | Spec | Conflicts and resolution |
|---|---|---|---|
| 1 | Owner look fixes `worktree-agent-afabbb7ef4721206b` (f1a0af1) | rev 115 | None (the branch already held main 5f5b83f). Revision 115 landed between 114 and 117 on its own. The rev 121 TracePath slow-crossing test rewritten for the 16 px corridor and Divine 8.5 -> 9.2 both kept. |
| 2 | Gamepad hints `worktree-agent-af04d480c09ef2fed` (dcfadda) | rev 120 | Code merged clean: the branch had already merged main's rev 121 selector (0c95670) and rev 123, and of the files it touches main had since changed only HudController (comments, ACH-02's `setRailTarget`) and HudLayout's `RAIL_ORDER` rename. GAME_SPEC: revision 120 placed between 117 and 121; Input map: the branch's line (main's text + rev 120's D-pad / L1 / R1 rail open); the Gamepad hints bullet added; the Achievements panel bullets stay rev 117's (the branch carried the pre-117 text); Mode control and Beam feedback stay rev 121's (56 px, no `1` `2` `3` glyphs, red-orange tint held 0.3 s; the branch carried the pre-121 text) with rev 120's "the pad's own art" note added. PROGRESS, LESSONS unioned; DECISIONS auto-merged. |
| 3 | Runners zones 7-8 `worktree-agent-ae758e43bdf716d1f` (bd8b823) | rev 116 | Only its two new commits (e4a2e10, bd8b823) were new. GAME_SPEC: revision 116 placed between 115 and 117; R19 and the Catch system text auto-merged. DECISIONS, PROGRESS, LESSONS unioned. `EconomyData.json` auto-merged both edits (rev 115 Divine `thaw.rarity` 9.2, rev 116 `catch.zoneChase`). |

After every merge: duplicate top-level function scan over `src`, `world`, `tests`, `tools`
(`build/int6/dupscan.py`: 0 each time), revision line order (`grep -n "^Revision 1"`), a single
`"spec_revision"` key, `node tools/rbx-check.mjs` (PASS each time) and the specs of the features involved:

- merge 1: FocusFrame, TracePath, SeamLayout, Seams, SeamMechanics, Huddles, WeatherHud, Weather, Wth02,
  Beam, Power, Focus, Thaw, Ice01, Ice02, Achievements, AchievementsUi, Titles, Ui, Economy, Overheat,
  DwellCue, CoThaw: 229 passed, 0 failed, 19 skipped (engine cases). Rev 121's instant-ice cases ("a click,
  crossings and a carried drag open nothing; a trace still opens", "on every zone's Small blocks a beam held
  on a drawn line registers") pass with the 16 px corridor.
- merge 2: PadHints, Power, Ui, UiSizes, HeatHud, Huddles, AchievementsUi, Style, Titles, Overheat, Beam,
  FocusFrame, Reveal, Charge, Guide: 159 passed, 0 failed, 3 skipped.
- merge 3: Catch, CatchLag, Escape, RunnerGround, Slick, Zones, TopSpeedGate, Economy, Movement, Thaw,
  Ice01: 93 passed, 1 failed, 10 skipped; the failure is `Zones.spec` "ZON-01 analytics" (AnalyticsService
  not emulated offline), in the DOM baseline.
- Before the gate, `economy_sim --check` on merges 1-2 (rev 115's Divine 9.2): PASSED; economy_model 32 / 0
  after merge 3.

Main's owner docs (9f5f0e3..b057653: owner inputs for miss feedback, seam gaps, synergy card animation,
rarity vs zone, silhouette pop, quick follow, thaw stutter; the coordinator handoff) merged last (cba13a7),
no conflicts.

## Spec revisions

GAME_SPEC header and `features.json` `spec_revision`: 123 (one `"spec_revision"` key). Revision lines 115,
116 and 120 appear once each, in numeric order with the earlier ones: 114, 115, 116, 117, 120, 121, 122,
123. Still reserved or in other branches: 118 tool stats (OVH-03), 119 secrets (SEC-01/02), 124 Heat
access, 125 thaw feel.

`game-plan validate`: ok, 100 features (98 + TRC-04 from rev 115 + PAD-02 from rev 120), 0 warnings.
`game-plan guard --base aac9d7c` (main before the counter passed 115): ok, "spec revision 114 -> 123".
`guard --base 9f5f0e3` (main, counter already 123) reports CAT-03, WTH-02, HDL-02 "acceptance changed" and
TRC-04, PAD-02 "added without a bump": expected, lower reserved revisions cannot raise a counter main
already moved past (LESSONS 2026-12-04). Every restated or new feature (CAT-03, WTH-02, HDL-02, TRC-04,
PAD-02) is `todo`, so nothing done needed re-verification.

## Final gate (`build/int6/merge-gate.sh int6-final` on cba13a7; later commits are docs only)

A copy of `Sandbox/thaw-a-pet/merge-gate.sh` with this worktree's `cd`, that also keeps the full sim
outputs (`build/int6/trace-int6-final.txt`, `catch-int6-final.txt`, `dom-final.log`, `gate-final.txt`).

- rbx-check: PASS (format ok, 0 lint/type errors and warnings, rojo build ok; `--fix` changed nothing).
- `game-plan validate`: ok, 100 features, 0 warnings.
- trace_sim `--check`: PASS, every gate. Beside and offset (5-40 px outside the corridor) melt nothing;
  "a new layer melts nothing in its first 0.9 s (instant layers 0.65 s) under a carried-over drag" (rev
  121's INSTANT_WARMUP with rev 115's corridor); ICE-07 class times small 3.20, medium 5.10, large 7.15,
  titan 9.35 s (within 15 %); Divine core, top heater with the synergy kit, 39.8 s (45 s +- 15 %).
- catch_sim `--runs 30 --check`: FAILED on exactly the three cut cells rev 116 left open: cut zone 7 71 %
  of chases loop (limit 70 %), cut zone 7 3.27 owner orbits / min and cut zone 8 4.42 (limit 2). The
  older zone 8 "33 % at the edge" cell does not appear. No other cell; catch-time gates pass (zone 7 / 8
  gear-matched Common 13.6 / 15.1 s); 7680 chases: 0 stuck, 0 inside an obstacle, 0 outside the zone,
  max leash 108 studs.
- economy_sim `--check`: PASSED (no refit). `docs/ECONOMY_SIM.md` regenerated once at the end (`--check
  --md`): byte-identical to main's, no diff (rev 115's Divine factor moves no reported number).
- economy_model: 32 pass, 0 fail.
- DOM specs (`--dom`, every spec): 844 passed, 38 failed, 128 skipped; new vs `dom-baseline-625f26a.txt`:
  only the two known `PetBuilder.spec` edge-contact failures (CAT-01-AC2 passed, no re-run needed).
  Integration 5 had 820 / 38 / 128: +24 passing, exactly the 24 new cases (SeamLayout 5, WeatherHud 1,
  PadHints 15, and one each in FocusFrame, Huddles and Catch).

Gate PASS except the three open CAT-03-AC9 cut cells (owner decision pending).

## Studio checklist index, batch A (one Rojo sync of this branch)

Integration 4's index (`docs/notes/INTEGRATION-4.md` "Studio checklist index, batch A") and Integration
5's additions (`docs/notes/INTEGRATION-5.md` "Studio checklist index, batch A", items 1-6) still apply;
add, in this order:

1. **Full suite** on a fresh Play (`QA:Invoke("runTests")`): new or changed specs `SeamLayout`,
   `WeatherHud`, `FocusFrame`, `TracePath`, `Seams`, `Huddles` (rev 115), `PadHints` (rev 120), `Catch`,
   `CatchLag`, `CatchEngine` (rev 116: 10 runners under 1 ms a tick, 16 under 1.6 ms with 2.4 x longer
   rays in Polar and the Sanctuary).
2. **Owner look fixes** (rev 115): `docs/notes/OWNER-LOOK-FIXES.md` "Studio checklist (coordinator)" steps
   1-10: thin seams 5-8 px on the phone, rounded bends and joints, no crossings, hit registration by mouse
   and touch (the 16 px corridor is an open owner call), gaps while melting (drawing vs melt progress), the
   head and accessories fading together, the Blizzard chip and toast after 1.5 s, the Synergy card
   (no "?", 0.25 s after the reveal, over an open panel, never over focus), no player-visible "Huddle".
   Fixed focus camera before and after; screenshots to an opus visual-review subagent.
3. **Gamepad hints** (rev 120): `docs/notes/PAD-HINTS.md` "Studio checklist" steps 1-9c with the Controller
   Emulator (Xbox and PlayStation layouts; `PlayerGui.Hud.PadQA:Invoke("state")`), including the TV view
   (Xbox One preset, 96 px margins) and the phone with the rev 121 centred selector; step 10 (the owner's
   real pad, PAD-01-AC1) in the owner session.
4. **Runners in zones 7-8** (rev 116): `docs/notes/RUNNER-LOOPS.md` "Studio checklist, zones 7-8 rev 116"
   steps 1-8 (long lines up to 108 studs, the cut chaser's clip for the owner, re-freeze about 20 s for a
   standing owner and none while chasing 60-140 studs behind, Speed 0, edges and vaults, phone
   readability, CatchEngine tick cost, 25 + 150 ms network). It supersedes the zones 7-8 list above it in
   the same note (Integration 5's item 6) where they differ.

## Open after this pass

- **Zones 7-8 cut chaser (CAT-03-AC9):** the three cells above stay failing; the owner decides from the
  Studio clip (`RUNNER-LOOPS.md` rev 116 step 2). Also the owner-accepted risk: no Speed upgrades catches
  22 / 72 pets in zones 7-8 (`catch_sim --gear 0`).
- **Rev 115 owner calls** (`docs/notes/OWNER-LOOK-FIXES.md`): Divine 9.2 (or widen the gate instead), the
  16 px hit corridor (`Trace.HIT_PX`), the synergy card over open panels, endgame thaws below Divine
  20-35 % faster at top melt speeds.
- **PAD-02 open questions** (`docs/notes/PAD-HINTS.md`): the analog R2 trigger's unmatched `InputEnded`
  (PAD-01), L1 / R1 for panel tabs, D-pad presses a CoreGui may consume.
- **Stale text, next spec revision (not opened here):** ACH-01-AC1 "50 titles" / "53 tiers", ACH-01-AC2
  "46 titles", GAME_SPEC §3 Counts "53 tiers" (code: 51 titles, 54 tiers); `design/ACHIEVEMENTS.md` row 24
  (`gen.huddle`) "Complete a huddle" while the game shows "Unlock a synergy" (rev 115).
- **CAT-03-AC1 vs rev 100 walks** (rev 116 note): the 78 %-of-walk top speed clause no longer holds since
  rev 100 and is not tested; needs a spec call.
- When OVH-03 (rev 118) and rev 124 merge (Integration 7), re-run `economy_sim --check`; if a window
  moves, `node tools/sim/economy_refit.mjs --match <main before them>`.
