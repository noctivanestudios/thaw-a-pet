# HEAT-ACCESS notes: spec rev 124 (Heat is access only; no overheat without a visibly full bar)

Owner input 2026-12-06: `design/owner-input/2026-12-06-heat-access-synergy.md` (part 1),
`design/owner-input/2026-12-06-overheat-kickout.md`. Branch `worktree-agent-a75676a72317eab68` from main
0c95670, offline, no Studio. Plan status unchanged.

## A. Heat is access only (R14)

- `EconomyLogic.heatFactor(heat, full)` = min(1, Heat / full-speed heat)^0.6. `meltSpeed` and
  `thawTimeAt` use it, so `IceLogic.thaw` (server and client prediction) and every sim follow. Below the
  full-speed heat (a class the Heat bonus opened a heater early) the slow-down stays; from it up Heat adds
  no speed. The P >= 4 ease (`ThawAssist`) and the R45 brittle / shatter bands still read P = Heat / full.
- `tools/sim/economy_model.mjs`: `thawWork` uses the same rule; a Heat talent has no thaw gain any more
  (its access value, a class a heater early, was never valued).
- UI: `UiText.upgrades.heaterFaster` ("Thaws every block faster", unused) is removed; no other text says
  a heater or Heat thaws faster (searched UiText, Notes, Talents, Abilities, Achievements).
- Thaw dwell seconds, Common, speed 1, Normal (`lune run build/heat/times.luau`; every zone has the same
  shape, the numbers are per class):

  | Heat vs the block | L0 before -> after | Thaw Speed 20 before -> after |
  |---|---|---|
  | at full-speed heat (P = 1) | Small 3.0, Medium 5.0, Large 7.0, Titan 9.0 (unchanged) | 1.7, 2.8, 3.9, 5.0 (unchanged) |
  | at the need, below full (Medium, Large P = 0.5) | 7.6, 10.6 (unchanged) | 4.2, 5.9 (unchanged) |
  | zone heater x10 (Small P = 10, Medium P = 3.3) | Small 0.8 -> 3.0, Medium 2.4 -> 5.0 | 0.6 -> 1.7, 1.3 -> 2.8 |
  | top heater (3M) on zones 1-7 | every class 0.6 (floor) -> class time | 0.6 -> 1.7 .. 5.0 |
  | top heater on Sanctuary | Large 1.8 -> 7.0, Titan 3.9 -> 9.0 | 1.0 -> 3.9, 2.2 -> 5.0 |

  Boosts (Double Heat x2, Heat Rush x2, weather, the power mode, warm vents) divide these as before.

- Heater prices (ECO-02 method, `node tools/sim/economy_sim.mjs --check`, 200 runs per table):

  | Run | G1 windows | ECO-03 zone 8 | G4 x24 wallet / kept playing / collector | Gates |
  |---|---|---|---|---|
  | main 0c95670 (rev 90 melt) | 10/10 | 7.99 h | 5.42e15 / 4.96e15 / 1.76e15 | pass |
  | rev 124, rev 90 prices (kept; before the rarity retune) | 10/10 | 8.00 h | 5.42e15 / 5.37e15 / 1.84e15 | pass |
  | rev 124, rev 89 prices (11T, 500T, 3.6Qa) | 10/10 | 8.00 h | 3.63e15 / 6.46e15 / 1.47e15 | pass |
  | final: rev 124, rev 90 prices, rarity retune (`docs/ECONOMY_SIM.md`) | 10/10 | 8.02 h | 5.43e15 / 5.36e15 / 1.84e15 | pass |

  The modelled player thaws at about its own heater, so pacing barely moves. The rev 90 raise lost its
  reason (the bonus melt speed-up), but reverting it lifts the stress tail 20 % nearer the clamp; the
  prices stay. Owner may choose the rev 89 prices (all gates pass).

- Rarity factors: the top-heater bench (Sanctuary, 3M, Thaw Speed 20, mouse) lost the core class's
  P = 2 speed-up (x1.52 on the dwell): Divine core 41.9 -> 53.7 s with the synergy kit, over the owner's
  ~45 s (+15 %) gate. `thaw.rarity` Legendary..Divine x0.8 (2.3, 3.8, 5.2, 6.5, 8.5 -> 1.84, 3.04, 4.16,
  5.2, 6.8): with / without the kit, Legendary core 19.0 / 21.7, Mythic 24.8 / 29.9, Celestial 32.1 /
  39.4, Transcendent 37.2 / 46.9, Divine 45.3 / 58.6 s (`lune run tools/sim/trace_sim.luau --times`).
  Common to Epic are unchanged (2.3-4.6 s, Epic core 15.7 s).
- Integration 7 (main had rev 115: 16 px corridor, Divine 8.5 -> 9.2): x0.8 applied to main's factors,
  Divine 9.2 -> 7.36. With / without the kit: Epic core 11.8 / 13.9, Legendary 14.3 / 17.8, Mythic
  20.9 / 27.3, Celestial 28.4 / 37.0, Transcendent 34.2 / 45.1, Divine 46.1 / 62.2 s (gate PASS,
  45 s +- 15 %). See `docs/notes/INTEGRATION-7.md`.

## B. False overheat (R42)

Evidence (owner Studio session on main 7dda8cd): `ThawOverheat value=26 fields=amber,small,normal`, every
crack before and after `ThawHeat value=0`; the owner saw no meter rise.

Reproduction: `tools/sim/trace_pipe.luau` runs the whole client/server pipeline offline (BeamController's
prediction, queue, contact groups, reports, adopt; Systems/Ice's checks, bank, contact clamp, replay,
overheat and re-syncs; Guard's token bucket) with latency, jitter, hitches, refusals, mode switches and a
settling camera; `build/heat/probe.luau` and `build/heat/fuzz.luau` drive it.

Findings:

1. With an honest client the two meters agree: 400 fuzz runs (zones 2-8, Small-Large, P 1-30, four
   hands, 0-0.2 s each way, jitter, 0.6 s hitches, refusals, mode switches): 79 overheats, none before the
   client's bar showed 90 %. The meter drift re-sync (2 %) pulls the bar to the server's every idle report.
2. The bar was never shown full. BeamController hid it the moment its own prediction reached capacity
   (`not mt.over`), then the server's notice cleared the meter and flashed an empty bar. A player looking
   at the bar saw it vanish or empty exactly when they were thrown out.
3. A report refused after it was taken ("too far", "face", "moved") sent no re-sync. The client kept that
   report's samples (tracing credit lowers its bar), the server did not: the server's meter ran up to 8.4 %
   above the bar until the next taken report, and that report could overheat before its drift check.
4. Nothing on the server guarded against an overheat the bar did not show. A client whose prediction
   misses excursions and whose meter share is not compared (old wire: only idle reports carried it)
   overheats with the bar low: fuzz with that divergence, 8 of 27 overheats came with the bar under 90 %.

The owner's exact session could not be replayed (no samples were recorded); the code paths above are
the ones that let the server end an attempt the bar did not show.

Fix (rev 124):

- Client: the bar shows full at an overheat until focus ends and the notice flashes it full
  (`BeamController` step, `PowerController.drawBar`). Every report carries the bar's share.
- Server: a refused report with samples re-syncs (`Systems/Ice droppedSync`). `OverheatLogic.hold`: when
  the replay overheats while the client's last share is under 75 %, the meter holds at 95 % and the client
  re-syncs; overheats within 0.75 s hold again; once per attempt (`EconomyData.overheat` shownMin, holdAt,
  holdTime). Reason counter `hold` in `traceRejects`.
- Gates: `lune run tools/sim/trace_sim.luau --only pipe --check` (honest: 0 overheats without the bar at
  90 %, 0 holds, bar at most 15 % under the server's meter; divergent client: 0 with the hold and more than
  0 without it). Specs: `tests/Overheat.spec.luau` (hold rules, numbers); `tests/OverheatEngine.spec.luau`
  reports the client's share (Play-only).

Open risk for the thaw-feel agent (not changed here): camera shake jiggles the drawn seams while aim
uses the unshaken camera (`f.camBase`). At 10 studs camera distance the shake reaches about 0.065 studs,
about half the contact half-width on a Small block (about 0.11 studs): a hand following the jiggling
seam can sit off the corridor, which is how "I aim clearly but it does not register" can fill the meter.

## Gate (build/heat/merge-gate.sh, before the last spec fixes; then the changed specs re-run)

- rbx-check: lint/types 0 errors, 0 warnings, PASS; game-plan validate ok (98 features); guard ok 123 -> 124.
- trace_sim --check: PASS, every gate (pipe gate included; Divine core 45.3 s).
- catch_sim: FAILED as on the baseline (known CAT-03-AC9 cells; catch_sim reads none of the changed code).
- economy_sim --check: PASSED; economy_model tests 32 pass, 0 fail.
- DOM specs: 808 passed, 40 failed, 127 skipped (baseline 807 / 38). New against the baseline: the two
  known PetBuilder edge-contact failures and Thaw.spec / Upgrades.spec, which still asserted the rev 90
  speed-up; both updated, and Thaw, Upgrades, Heat, Overheat, OverheatEngine re-run with `--dom`: 43
  passed, 0 failed, 7 skipped (Play-only).

## Studio checklist (batch; not run here)

1. Zone 2-3 blocks at Heat well above need (heater two tiers up): the thaw time equals the Thaw Speed /
   boost time only (Small about 3 s at Thaw Speed 0 and speed 1, as at the zone's own heater); the ease
   (straighter lines) still shows from P = 4.
2. A block opened a heater early by the Heat bonus (Medium at P = 0.5) still thaws slower than its class
   time.
3. Heater card: "Heat a -> b (next heater)" only; no "faster" text anywhere in Upgrades.
4. Overheat: sweep off the lines on an Amber block; the bar fills, pulses from 75 %, shows full, flashes
   full; the overheat comes only after the full bar; analytics `ThawOverheat` then.
5. Refusal: step behind the face plane while tracing ("face"): the bar jumps to the server's value at once.
6. Server log `traceRejects` has no `hold` in an honest session (a hold means the bar and the server
   disagreed).
