# Thaw fixes after the Studio full-matrix QA (2026-12-05)

Branch `worktree-agent-ad80117c57dbf8591` (off `main` 625f26a). Offline only: no Studio session was
used, so every item still needs the Studio checklist below.

| # | Finding | Fix | Commit | Offline evidence |
|---|---|---|---|---|
| 1 | P1 one steady pass on Legendary/Divine stops at 0.96-0.99; line ends stay open | End samples take the contact the spot's cut-off window lost (`TraceLogic.endBoost`, 1 in the middle, at most 2 at an end); a swept step shares its time over the stretch it covers | 1119c5b | trace_sim `steady`: Legendary-Divine lines opened by one pass 0/788 -> 3276/3276, blocks 0/220 -> 220/220, least-melted end sample 0.675-0.722 -> 1.000; TracePath: both ways, 30/60 fps, a 1.1 x pass leaves every sample at 1/1.1 |
| 2 | P1 dwell bar (AlwaysOnTop BillboardGui) never in captures | ScreenGui frame placed each frame from `WorldToViewportPoint` (`Logic/DwellCue`): 44 x 7 px, no text, 12 px over the ember, under it near the HUD band, 8 px inside the safe area, hidden behind the camera | f43446b | DwellCue.spec (desktop 1920 x 1080 and 667 x 375 phone sweeps) |
| 3 | P2 nozzle 0.76 / 0.92 studs from the face mid-trace | `FocusFrame.keep` every frame after the stance: outward-only eased turn (<= 40 deg), one step back if needed | 90b14c9 | FocusFrame.spec: nearest nozzle -0.08 without, 1.35 with the keeper over 768 swaying stances |
| 4 | P3 Away / huddle card swallows the next click on a block | Notice cards are not `Active` (only their buttons take taps); the Away card hides in Thaw focus | d57805f | Ui.spec rule test (client UI needs Studio) |
| 5 | P3 heater and arm cover the leftmost line on a wide face | Stance and framing kept (FRONT 2.0 / SIDE 2.95 break the framing specs); heater + right arm fade to 0.7 while they cover the beam's point or the hit line (`FocusFrame.covers`) | 0e77052 | FocusFrame.spec: cover found in 1530/2560 stances, far half of wide faces never covered |
| N5 | Codex verification audit: a warm-up break cleared every layer | `heldLayer`: `dropHeld` clears only the layer holding contact | 415acf5 | TracePath N5 test (fails before: marker on layer 2 swept) |

The trace times moved with item 1: Divine core with the synergy kit 41.9 s -> 39.6 s median (gate
45 s +- 15 %).

Gates at 0e77052: `node tools/rbx-check.mjs --fix` PASS; `trace_sim --check` every gate PASS (flow
432/432, chaos <= 0.3 %, swipe / flick / wobble 100 %, steady 3276/3276); all 85 specs with `--dom`
566 passed, 37 failed, 89 skipped; the 37 failures are the same names as the 625f26a baseline
(`C:/Noctivane/Sandbox/thaw-a-pet/dom-baseline-625f26a.txt`; 555 passed there, 11 new tests here).

## Studio checklist (player pace; desktop and a 667 x 375 phone in the Device Simulator)

1. Steady pass: on a Legendary and a Divine block, trace each line once from end to end at an even
   pace without stopping at the ends. Each line opens fully, both tips included (BeamQA `seams`:
   `closed = true`). The middle does not open visibly sooner than before.
2. Dwell bar: hold the beam on one spot. The bar shows 12 px above the ember, no text, fills to the
   end, and appears in `screen_capture` and `video_capture`. Trace near the top of the face: it flips
   below the ember, never under the HUD band. On the phone it stays inside the safe area and at least
   12 px from EXIT and the jump button. BeamQA `state.dwell` matches.
3. Nozzle: trace a whole Rare Small and Epic Medium block at player pace. BeamQA `state.nozzleMin`
   stays >= 1.2; the character turns out smoothly (`keepTurn`), no jitter, no visible step.
4. Popups: with "While you were away" and with "Huddle complete!" showing, click (desktop) and tap
   (phone) the ice, also where the card covers it. The thaw starts on the first click or tap. Close
   and Follow them still work. The Away card hides in focus and returns after it.
5. Wide face: on a Large or Core block, aim at and trace the leftmost line (and the rightmost from the
   other side). The heater and arm turn see-through (`state.heldFade` 0.7) and the line stays
   visible; tracing lines further in, the heater is solid again. Check heater tiers 1 and 12.
6. N5: no visible change; on a multi-layer block, alternate short touches on two lines, then trace
   normally. The melt behaves as before.
