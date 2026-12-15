# TRC-02 Studio gate fixes (2026-12-05)

Branch `worktree-agent-a55b8717d86f21537` (off `main` f2600fc). Offline only: no Studio session was
used, so every item still needs the Studio checklist below. Gate captures:
`C:/Noctivane/Sandbox/thaw-a-pet/trc02-gate-2026-12-05/` (D6, D7, P1-P3).

| # | Finding | Root cause | Fix | Commit | Offline evidence |
|---|---|---|---|---|---|
| 1 | HIGH D6: one pass at 1.0 x the closing pace leaves dashed remnants (0.95-0.99) | The steady model was the only pass the gates knew. A real pass is never steady: the hand's speed swings, frames vary, the pointer snaps to whole px and wanders across the line, a hand lags round bends and a frame's stroke is a chord that cuts them. Each leaves some samples 2-15 % short although the pass as a whole kept the pace (a perfect hand at 1.0 x opened only 96 % of lines, least melt 0.83) | Finish rule (`TraceLogic.finish`, Config/Trace `FINISH_*`): while the beam is warm on a line, the line closes as a whole once its melted share >= 0.9, no sample < 0.7, and every sample under the spot >= 0.9 (the spot's own work is never cut short, so the trace times hold). Client and server run it in `TraceLogic.sample`, so the replay matches | 8317ed5 | trace_sim `pass` (new: TraceHand.pass, mouse ppu 80 jitter 3 px, touch ppu 35 jitter 6 px, dt +-20 %, speed +-10 %, 20 ms lag, whole px; 240 blocks); TracePath: real passes finish at 1.0 x and do not without the rule, 1.2 x stays open, finish unit tests, server replay equal |
| 2 | MEDIUM P1: Small lines under 8 px on a 667 x 375 phone (thinnest 6.9) | The MIN_PX floor used the face centre's px per stud straight on (view height over the frustum at the camera's distance) for the whole layer. The focus camera sees the face from the side and above, and its far part is deeper | Each drawn sample is at least MIN_PX across where it is (`FocusFrame.acrossPx`), never wider than the contact; the contact counts with the thinnest line's px per unit (`FocusFrame.thinPx`). A view under PX_MIN (smallest Small face: 23.7) still draws 8 px; only the contact clamps to the server bound, and it covers the drawn line. The layer is redrawn once when the framing settles | 2d12485 | FocusFrame.spec AC7 (every size, both faces, 3 yaws, both sides, every layer, at 667 x 375): thinnest drawn line 6.01 -> 8.00 px; widest Core line 10.23 -> 8.00 px (no fattening) |
| 3 | MEDIUM P2, P3: the pen sign and another block's name tag cover the traced face on the phone | BandClear only hid billboards under the HUD band; FocusClear only faded followers and characters | BandClear also hides billboards whose screen box overlaps the face (`FocusFrame.boardBox`, `pxRect`; same registry, same change-only passes). FocusClear fades world props on a sight line to 0.85 with their decals and turns their SurfaceGuis off; candidates come from one `GetPartBoundsInBox` over the camera-to-face box at focus start (again only after the camera moved 2 studs); ground, block and parts over 24 studs never fade (`FocusFrame.isProp`). Both restore on exit | 856421f | FocusFrame.spec P2/P3 geometry test (tag over / beside / behind; box size, Scale, SizeOffset; sign on a sight line; ground, curb, block, pet not props) |
| 4 | LOW D7: holding the beam on a closed line shows the white hit glow | `showBeam` always lit the glow ball | `TraceLogic.onClosed` (on a line whose spot there has no open sample; where lines meet, the open one wins); the glow and its light hide there, stay on open lines | 90a95ac | TracePath AC8 test |

## Item 1 numbers (realistic pass, one per line; lines opened)

| | 0.9 x | 1.0 x | 1.1 x | 1.2 x | 1.3 x |
|---|---|---|---|---|---|
| mouse, before (f2600fc) | 32.5 % at 0.95 x | 2.2 % | 0.4 % | 0.2 % | |
| touch, before | 6.1 % at 0.95 x | 0.0 % | 0.0 % | 0.0 % | |
| mouse, after | 98.5 % | 95.6 % (+2.9 % open only under the last spot) | 53.8 % | 1.7 % | 0.2 % |
| touch, after | 78.9 % | 60.6 % | 18.3 % | 0.1 % | 0.0 % |

Lines left open with only slivers (every open sample >= 0.9, the D6 dashes) after one 1.0 x pass:
mouse 0, touch 0. Touch lines that stay open have real gaps: a 6 px wander against the phone's 6 px
contact leaves the line; the gap shows and a second touch closes it.

New "too fast" threshold: 1.2 x (was 1.1 x). A steady 1.1 x pass leaves 0.91 everywhere, the same thin
remnant as the gate's dashes, and a real 1.0 x hand has local 1.1 x stretches, so 1.1 x now finishes.
A steady 1.2 x pass leaves 0.83 (share under 0.9) and stays open; a real 1.2 x pass finishes 1.7 % /
0.1 % of lines. Gaps stay visible for passes clearly too fast.

Thresholds tried (Divine core with the kit, gate 45 s +- 15 % = 38.25-51.75 s): share 0.9 / min 0.7
without the spot condition 38.0 s (fails; mouse 98.6 %); spot 0.8 38.4 s; spot 0.85 38.6 s; spot 0.9
39.0 s (chosen; baseline 39.1 s).

## Gates

- `node tools/rbx-check.mjs --fix`: PASS (StyLua, selene, luau-lsp 0 errors 0 warnings, Rojo build).
- `lune run tools/sim/trace_sim.luau --check`: every gate PASS. Fair fights mouse 100 % (4.9 s),
  touch 100 % (3.5 s); chaos <= 0.3 %; steady 3276/3276, 220/220, 5280/5280; pass gates (above); flow
  432/432; Divine core with the kit 39.0 s.
- All specs `--dom` (Lune): 576 passed, 37 failed, 90 skipped; the 37 failures are the same names as the
  625f26a baseline (`C:/Noctivane/Sandbox/thaw-a-pet/dom-baseline-625f26a.txt`): no new failure.

## Studio checklist (player pace; desktop and a 667 x 375 phone in the Device Simulator)

1. D6: on an Epic Core and a Divine Core block, trace every line once at an even, slightly careful
   pace (mouse, then touch). Every line closes on that one pass, no dashed remnants; a line left with
   a visible gap shows it and closes with a second touch there. A deliberately rushed pass (about
   1.2 x) leaves visible gaps.
2. P1: on the phone, Small, Medium and Core blocks, both faces: measure the thinnest line edge in a
   capture: >= 8 px everywhere; Core lines not visibly fatter than before (about 8-9 px).
3. P2, P3: stand so the pen sign is between the camera and the face, and with another block's tag
   behind the face: in focus the sign fades (lettering off) and the tag hides; both return on exit.
   Signs, decor and the ground elsewhere are untouched. BeamQA `billboards.over` counts the tags.
4. D7: hold the beam on a closed line: no white ball; on an open line next to it the glow shows.
5. Regression: dwell bar, nozzle keep, heater fade and the HUD band hiding as in
   `docs/reviews/2026-12-05-thaw-qa-fixes.md`.
