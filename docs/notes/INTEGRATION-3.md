# Integration pass 3 (2026-12-05, offline, no Studio)

Branch `worktree-agent-ae0e5558b9d042aeb`, from main 1a34fb2 (4dbf675 + Studio queue notes); main 318388a
(integration pass 2: Runner paths, QA fixes, Overdrive, spec rev 104; spec rev 106) and then main 1151847
(Fixes R5, spec rev 111) merged last at the coordinator's request, so main can fast-forward here. Open blocker: the runner-path gate (below).

## Merges (`git merge --no-ff`, in order)

| # | Branch | Spec | Conflicts and resolution |
|---|---|---|---|
| 1 | Wishlist `worktree-agent-a5fbde770bd1c418b` (with Hooks `worktree-agent-a9dd79d489ddfd569`) | rev 96, 101 | `Systems/Ice` and `init.server`: main's co-thaw, rite, rare-rest and comet code kept, plus the BeamRelay require, `BeamRelay.publish` after the bank update and `start("BeamRelay")`. `AlbumLogic` auto-merged into two `chanceLine` functions (no conflict marker; the second silently won): one function now gives the rev 101 condition words and then the RAR-01 rest ("0.12% of new blocks in X at night, at most 1 per zone every 30-60 min"); Bestiary passes `e.cond`; `BestiaryResearch.spec` checks the words before the rest. GAME_SPEC revisions 92, 93, 96, 97, 99, 101, 102 in order. |
| 2 | Fixes R4 `worktree-agent-a424a1c6f1b31faa4` | rev 103 | `init.server`: only the BeamRelay lines' place differed; one copy kept. Its Hooks-vs-main resolution of `Systems/Ice` is identical to pass 3's: against main 4dbf675 the file differs only by the BeamRelay require and publish lines (co-thaw, rite, shell, weather, comet code intact). |
| 3 | Speed levels `worktree-agent-a7df99d5059bcc41a` | rev 100 | `economy_model.test` imports from both sides; revision 100 between 99 and 101 (header and `spec_revision` 103). `ECONOMY_SIM.md` regenerated with rev 99 (daily day 7 = 15 min). |

| 4 | main 318388a (pass 2 + rev 106) | rev 104, 106 | `init.server` keeps BeamRelay and Overdrive (both requires, both `start`); `Net` keeps the rev 101 `SetWishlist` and pass 2 `ShopAction` comments; GAME_SPEC header and `spec_revision` 106, revisions 103, 104, 106 in order; R19 carries the rev 98 and rev 100 edits and both measured lists; the Upgrades line keeps Boots 0–48 (rev 100) and adds the rev 106 Cooling, Heat Capacity and Precision rows. |
| 5 | main 1151847 (Fixes R5, spec rev 107-111 docs) | rev 111 | GAME_SPEC: the HUD line takes main's (Achievements, rev 111); the Screens line keeps the rev 96 Trades button and adds rev 111's Style tab; header and `spec_revision` 111. No code conflicts; no duplicate functions (scan of src, world, tests, tools). |

Docs were unioned (`resolve-union.py`); PROGRESS keeps one copy of each line.

## Blocker: runner paths (rev 98) x Speed levels (rev 100), CAT-03-AC9

After the main merge, `lune run tools/sim/catch_sim.luau --runs 30 --check` FAILS the runner-path gate
(main alone passes it, numbers from `docs/notes/RUNNER-LOOPS.md`; this branch passed its catch_sim check
before the merge, which had no path gate yet):

| Cell | Limit | main alone (RUNNER-LOOPS.md) | merged |
|---|---|---|---|
| close Z7 loops / min, chases with a loop | 2.0, 40 % | 1.49, 27 % | 2.04, 44 % |
| cut Z7 loops / min, loop %, owner orbits / min | 6.0, 70 %, 2 | 4.30, 62 %, 0.43 | 6.37, 88 %, 3.11 |
| cut Z8 loops / min, loop %, owner orbits / min, edge | 6.0, 70 %, 2, 30 % | 4.97, 61 %, 0.54, 26 % | 7.01, 97 %, 2.98, 33 % |
| cut Z4 at the edge | 30 % | 22 % | 30 % |

Cause, isolated with `--loops --check` probes (logs `build/int3/loops-*.txt`, ignored by git): the owner's
walk. Rev 100 makes the zone's expected Speed walk 16 + 1.6 x gear (44.8 studs/s in Polar, 49.6 in the
Sanctuary; was 24.1 and 25.5), about twice the runner's speed there, and an owner cutting across the circle
gets ahead on every new line, so the runner jukes round them again and again: the "runs in circles" the
owner reported before rev 98 comes back in zones 7-8 for a player with the expected Speed.
- Old walk (24.1/25.5) with everything else merged: 2 failures left (cut Z8 6.05 loops/min, 75 %; the
  longer rev 100 `zoneRunUp` 1.1 chase).
- Old runner ceiling (`maxSpeed`), new walk: no better (9 failures). Runner speed per zone
  (`--speedstep`, now 0.08): 0.03 fails 8, 0.15 fails 27, 0.22 fails 39.
- Steering constants (`--set`): `LEAD` 0.15/0.1, `UNWIND` 8/14, `WIND_FREE` 1.0, `OWNER_AHEAD` 22,
  `PASS` 9, `LINE_MIN` 1.0 and a mix: none passes (7 to 10 failures; the cut chaser stays above its
  limits in zones 7-8).

Not fixed here: it needs a steering change for an owner about twice the runner's speed (Runners owner,
`CatchLogic` line rules) or a design call on the zone 7-8 walk against runner speed (owner; the rev 100
speed stays as approved). `catch_sim --speedstep x` was added for these probes (tuning only, like
`--step`/`--runup`).

## Economy after the merges (`node tools/sim/economy_sim.mjs --check --md docs/ECONOMY_SIM.md`)

check PASSED, 200 seeds. G2 worst day 7 / session 0.765 (ceiling 0.83; the Speed branch alone read 0.825
before rev 99). G1 10/10. ECO-03 zone 8 at 8.53 h. Walk gate: no one-way trip over 60 s; median Speed at
unlock 0/4/10/17/24/29/37/46, one way to the entry at that level 12-56 s, at max Speed 3-54 s.
catch_sim `--runs 30 --check` PASSED before the main merge (see the blocker after it); economy_model tests 29/0.

## Fix 1: zone gating at the top Speed (rev 100)

- Jump (engine defaults, Creator Docs: `Workspace.Gravity` 196.2, `CharacterJumpHeight` 7.2,
  `CharacterJumpPower` 50, `CharacterUseJumpPower` true; the game sets none of them): rise 7.2 studs
  (6.37 in JumpPower mode), 0.54 s airborne, 34.7 studs across at 64 studs/s, 38.8 at 71.68 (Speed 48 and a
  full Sure-foot line). Walking faster lengthens a jump, never raises it.
- Geometry (`world/`): the frost barrier Seal is 36 x 33 x 4 (now `Biome.SEAL_HEIGHT`/`SEAL_THICK`), above
  the boundary lid over the gate (`Bounds.GATE_TOP` 25); boundary walls reach 200. One 60 Hz frame at 71.68
  moves 1.2 studs (no pass-through). In every gate passage the highest surface a player reaches with
  top-speed jumps is 2.0 (exit gate plinth; Sanctum 9.2, a ledge), so no jump tops a Seal.
- Server: access is already enforced in code, not only by geometry. `Zones.checkPresence` (1 Hz, R13)
  returns a player in a locked zone to the last safe spot; `Movement.allowedAt`/`Movement.check` refuse
  trace, ring and unlock actions there; `Ice` refuses blocks of a locked zone. One jump past any Seal lands
  inside the locked zone, so R13 is what holds it. Nothing changed in the speed or the walls.
- `tests/TopSpeedGate.spec.luau`: 3 offline tests (2 plain, the passage check with `--dom`), 2 engine tests.

## Fix 2: variant twinkle in Pets cards and previews (CNT-02)

The Pets cards (`PetDisplay.viewport`), the Pets detail preview and the Bestiary preview put the twinkle
inside the ViewportFrame, which draws no nested UI. `PetDisplay.twinkleBeside(holder, vp, look)` now draws
it in the box the viewport fills, one ZIndex above; `PetDisplay.viewport` holds only camera and model;
`uiSparkle` errors on a ViewportFrame parent. `Cnt02.spec` "twinkle beside the viewport" (fails on the old
card call, checked).

## Studio checklist (one agent, after the merge; Rojo synced)

1. Server specs: `game.ServerStorage.QA:Invoke("runTests", nil, "TopSpeedGate")`, then `"Cnt02"`,
   `"Zones"`, `"Movement"`, `"BestiaryResearch"`, `"Rar01"`, `"Wishlist"` -> no failures. Read the
   `[TopSpeedGate] walk 71.68: apex ..., ... across` line: apex <= 8.0, across 20-44.7 studs.
2. Top speed at a barrier, desktop: `setForQA` boots 48, Amber locked. Run at Amber's frost barrier and
   jump into it 5 times, also diagonally at the gate posts: the character never passes; walk on top of
   nothing in the passage. Then QA-move inside Amber: back in Birch within 2 s.
3. Twinkle, 667x375 phone and 1080p: `QA:Invoke("grantPet", uid, "moss_bun", 1.2, "golden", 1, 9)`. Pets:
   the card and the detail show the gold marks over the pet (they pulse); Bestiary preview of a caught
   golden look shows them too, the wishlist star stays above them. Low effects: the marks hold still.
   Screenshots through the visual-review subagent.

## Evidence lines (offline parts)

- `--evidence "ECO-01-AC3=integration pass 3 (rev 99 + rev 100): economy_sim --check PASSED, walk gate none over 60 s; median Speed at unlock 0/4/10/17/24/29/37/46, one way 12-56 s, at max Speed 3-54 s; docs/ECONOMY_SIM.md 'Walking from pen 1'"`
- `--evidence "CNT-02-AC1=twinkle beside the viewport on Pets cards, Pets detail and Bestiary preview (PetDisplay.twinkleBeside); Cnt02.spec 'twinkle beside the viewport' passes, fails on the old in-viewport call; Studio visual pending"`

## Final gate (`build/int3/merge-gate.sh` on 604cc75 + notes)

rbx-check PASS; plan validate ok (96 features); trace_sim PASS; economy_sim PASSED; economy_model 29/0;
catch_sim `--check` FAILED (the runner-path cells above only); DOM specs 749 passed, 38 failed, 120
skipped, new against `dom-baseline-625f26a.txt`: only the two known PetBuilder edge-contact failures. The
run on 5473861 also listed `FollowRest.spec` "rest layout cost" (longest slice 5.07 ms under the gate's
load); it passed alone twice (2.69 and 2.77 ms) and in this run: a wall-clock budget, not a regression.

