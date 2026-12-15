# Codex audit C (2026-12-05)

Scope: `7cca0be..c2e5620` on `main`, read-only, gpt-6.2-sol medium. Full output:
`C:/Noctivane/Sandbox/thaw-a-pet/codex-audit-2026-12-05c/RESULT.md`. Codex found no P0 or P1 issue and
re-ran the gates: DOM suite 626 / 37 / 93 (all 37 in the baseline), focused suite 168 / 0 / 3,
trace_sim, catch_sim (7,680 chases, 350 vaults), economy sim and 24/24 model tests.

Each finding was checked against the code before any fix: a test that fails on the old behaviour (an
offline probe of the old rule where the code is client-only), then the fix, then the same test passing.
Fixes on branch `worktree-agent-a4782ddb4f57a4f2b` (off `e979fd6`). Thaw fixes keep the client and
server replay identical (`TraceLogic.replay` = sequential `TraceLogic.sample`; `trace_sim --check` PASS
after each).

| # | Sev | Finding | Verdict (evidence) | Fix | Test |
|---|---|---|---|---|---|
| Catch | P2 | Zone-wide refreeze can put the block on a snow drift (`Catch.zoneSpot` uses the runner floor query, which includes drifts) | handed to the CAT-03 agent | — | — |
| 1 | P2 | Exit drops queued samples when the contact width changes (`BeamController` final flush sends at most 2 reports) | confirmed: the contact width changes every frame while the focus camera blends in (`CAM_BLEND` 0.4 s), so each sample became its own one-contact report and the queue outran the 2 exit reports. Offline sender simulation (24-frame blend, Exit at frames 2-60, the server's token bucket 15/s burst 20): up to 23 samples left behind at Exit on frame 28 | cf07052: the contact is latched for each report interval (`BeamLogic.queueContact`, never past the server's `TraceLogic.serverContact`); a due flush drains the whole queue (`BeamLogic.drain`); Exit sends up to `EXIT_REPORTS` 4 (`exitDrain`) | Beam.spec "audit 05c #1": 0 samples left at every Exit frame, none over the rate limit, server melt = client melt |
| 2 | P2 | The closing stroke can count time after the lift | confirmed: the release was stamped at the next render step, so a 200 ms frame with the lift 10 ms in charged 0.200 s of melt; the Exit path did the same | bdd50d8: the release keeps its own timestamp (`BeamLogic.release`); the closing frame charges only up to it (`releaseDt`), in the frame and on Exit; a cancelled touch (`UserInputState.Cancel`) ends the stroke with no closing charge. The server stays authoritative (bank scaling unchanged) | Beam.spec "audit 05c #2": old 0.200 s, new 0.010 s (frame and Exit); cancel melts nothing; a forged report is still scaled by the bank |
| 3 | P2 | `QA.runTests` can mutate the wrong profile (the engine specs take the first player) | confirmed: with two players in a Studio server, `Players:GetPlayers()[1]` picks one that is not on the allowlist and not the caller | 6d5fee1: `runTests(userId)` resolves and checks its target (in the server and `QA.allowed`), refuses an unknown or unlisted target, refuses a second run while one is in flight, and passes the target to the specs as the `QaTarget` attribute; the 31 engine specs use `tests/QaTarget.luau` (the target, else the sole player; never the first of many) | QaTarget.spec (old rule FAIL, new PASS); QA.spec engine "audit 05c #3" (Studio Play) |
| 4 | P3 | Re-entry can accept the previous visit's `traceSync` | confirmed: a late layer-1 sync of the first visit satisfied the new visit's confirmation gate while the server was on layer 2 | d0b2934: each entry has an id (client `entrySeq`), sent with `TraceBegin`, validated (whole number 0..2^31, else "args") and echoed in `traceSync`; the client takes only its own entry's sync (`BeamLogic.syncFor`) | Beam.spec "audit 05c #4": stale sync old taken, new refused, fresh accepted; Ice02.spec engine: bad ids refused, begin and re-entry store theirs (Studio Play) |
| 5 | P3 | The Notes fixture produces a real payout log while testing a locked zone | confirmed as plausible: `pine.sparkA` pays exactly 480,000 (`NoteLogic.reward`); NotesEngine.spec's locked-zone test (added in 76c4221, 11:57) opens Pine for a moment, pays it through the live path and locks Pine again, so any later QA run of that spec writes exactly that log with Pine locked afterwards. The first sighting predates 76c4221 and cannot be this fixture; Codex found no gameplay path that pays with the zone flag false | 41c6a35: every payout line records the server's zone flag ("zone pine open" / "LOCKED"); while a Studio fixture runs (`Notes.fixtureForQA`, Studio and allowlist only, set by NotesEngine's keep/restore) the line starts `[notes][test]` and the notice carries `test`, which the client neither toasts nor bursts (`NoteLogic.shows`) | Notes.spec "audit 05c #5" (old line had no flag and equalled the fixture's: FAIL; PASS now) |
| 6 | P3 | FocusClear: a detached prop misses fade restoration | confirmed: the step wrote only to an instance with a parent and dropped the record at 0, so a prop that left while faded came back at 0.85 with its lettering off | 525a492: the record step is `FocusFrame.fadeTick`; a model no longer in the Workspace is restored at once (value and target 0, written) before its record is dropped; no fade starts on a detached candidate; `stop()` gives an orphaned SurfaceGui its Enabled back | FocusFrame.spec "audit 05c #6": old 0.85, new 0 (leaving mid fade-in, fully faded and mid fade-out) |
| 7 | P3 | Phone HUD: the last fallback still places buttons that do not fit | confirmed: 540 x 210 under a 150 px strip put Daily at frame (385, 112) on the bottom toast; 480 x 200 and 568 x 220 also put Settings there, all below the room | da93f5a: when nothing fits, the bar keeps the shown buttons that fit and its last slot holds More (three dots, no text); the rest are its menu, a row under the bar shown only while open. Thaw focus (Home alone) needs no More; More mirrors a folded Daily dot | Ui.spec "audit 05c #7": 4 no-fit frames, rest layout and open menu keep every gap (old layout FAIL) |
| 8 | P3 | Phone performance: Hearth resolves every owner's follower every frame (`SkillFxController`) | handed to the Keen marker agent | — | — |

Not changed: `Bonuses.quietForQA` stays as it is; requiring `QA` there would add a require cycle
(QA -> Perks/Pets -> Bonuses). CatchEngine.spec was touched only for its `QaTarget` lines.

## Gates

Offline merge gate on `da93f5a` (`C:/Noctivane/Sandbox/thaw-a-pet/audit-c-gate/merge-gate.sh`):

- `node tools/rbx-check.mjs --fix` PASS (StyLua, selene and luau-lsp: 0 errors, 0 warnings; Rojo build
  ok). `node tools/game-plan.mjs validate`: 86 features, 0 warnings.
- `trace_sim --check` PASS (every gate); also run after each thaw commit.
- `catch_sim --runs 30 --check` PASSED; `economy_sim --check` PASSED; economy_model 24 pass, 0 fail.
- DOM suite (`run_specs --dom`, all specs): 632 passed, 37 failed, 93 skipped. All 37 failures are in
  `dom-baseline-625f26a.txt` (no new failures; Codex's run on `c2e5620`: 626 / 37 / 93).
- The engine cases (QA.spec "audit 05c #3", Ice02.spec entry ids, NotesEngine.spec, the 31 specs on
  `QaTarget`) load offline and skip ("needs Play"); they still need a Studio Play run.

## Studio checklist (thaw items and HUD)

- Exit right after a fast stroke while the camera settles (within 0.4 s of entering), on desktop and
  phone: re-enter the same block; the stroke's melt is there and matches what was drawn; the log has no
  `drift` or rate-limit rejects for TraceUpdate.
- Lift and Exit in the same frame on a slow frame (or a phone): the closing stroke stops at the lift; a
  cancelled touch (notification shade, call) melts nothing after it.
- Re-entry with latency (Network Simulator, 300 ms or more): leave and re-enter the same block inside its
  8 s reservation; the new visit waits for its own sync (`entry` echoed in `traceSync`) and never takes
  the previous visit's layer.
- HUD at 540 x 210 (touch, Device Simulator custom size): More in the bar, nothing over the toast or the
  jump button at rest; More opens a row with the folded buttons, drawn over the main HUD's top row
  (`HudTop` and `Hud` share DisplayOrder 5, untested offline); choosing one closes it; a claimable Daily
  dot shows on More; Thaw focus shows Home alone with no More.
- Engine specs in Play through `ServerStorage.QA:Invoke("runTests", uid)`: QA.spec "audit 05c #3",
  Ice02.spec (entry ids), NotesEngine.spec (payout lines `[notes][test]`, no toast), and one full run to
  confirm the 31 converted specs find their target.
