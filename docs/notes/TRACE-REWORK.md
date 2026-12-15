# Thaw trace rework (2026-12-04, spec revision 66, TRC-01; superseded by revision 69, TRC-02, below)

Owner brief: "the cursor path is not checked precisely: moving almost anywhere off the lines still grows progress, so there is no skill". Decision record: `design/DECISIONS.md` "spec revision 66". Rules: GAME_SPEC R3, R4, §4 Thaw. Earlier history: `docs/notes/THAW-REWORK.md` (rev 24).

## Root cause

Rev 24's `TraceLogic.advance` ran the head at the heat rate towards the beam's nearest point within [head − 0.25, head + 0.6], whenever the beam was within the tolerance (0.55 + 0.04 per Beam level, ×1.5 with Wide Beam, uncapped). Progress was paced by the heat and gated only by where the beam was, not by how it moved:

- a still beam resting 0.6 ahead of the head heated the seam at full rate;
- circles or random strokes that passed near the head kept it moving;
- at high Beam levels the "tolerance" covered most of a small block's face;
- the server checked one self-reported point near the new head, so it could not tell a trace from a stroke.

## Model now

`Config/Trace` holds every number. `Logic/TraceLogic` is the only implementation; the client and the server run the same code.

- **Tracer** (`tracer`, `feed`, `heat`, `sync`). Each seam has a traced front (`reach`) and a heat front (`heads`).
  - `feed` sweeps the stretch between two samples in steps of at most 0.06 units (up to 100 steps), so fast strokes and 12 fps count the line they crossed.
  - The pen (the beam's place on the seam) follows the beam's projection within [head − 0.25, head + 0.5]. Per step it moves at most 1.2 × the step's length, and only while the beam is within the corridor. At the seam's very end the last 0.3 units snap.
  - The traced front is the furthest point the pen reached. A beam mark is recorded each time it passes another 0.25 units; mark 0 is the landing point.
  - `heat` moves the heat front towards the traced front at the heat rate while the pen is on. The first 0.12 s after a (re)join are held back and paid out once the beam stays.
- **Joining.**
  - A started seam can be picked up from 0.25 behind its heat to 0.15 past its traced front.
  - A fresh seam starts within 0.15 of either end; its end is fixed once it has heat.
  - In both cases the beam must be within 0.7 × the corridor of the line.
  - With several candidates, the last seam traced wins, then the nearest seam to continue, then the fresh end the motion runs along.
  - Lifting a seam that was only landed on forgets that landing.
- **Corridor.** TraceTolerance is the Modifiers stat `tolerance`: 0.35 + 0.005 per Beam level, capped at 0.5; Wide Beam gives the cap at every Beam level (owner: "Change what it gives"; was ×1.5) and, since rev 68, thaw speed ×1.4 (owner: "Faster thawing ×1.4"; was ×1.25), a separate stat that never widens the corridor. A finger gets ×1.25, never past the cap (`corridor`). The server checks with the finger corridor + 0.02 (`serverTolerance`).
- **Server** (`verifyMarks` in `Systems/Ice.onUpdate`, after the rate, budget and direction checks). A report is refused if:
  - the marks start past what the server verified ("gap");
  - any mark lies outside its window or the corridor ("off"), or the landing is not at the traced end ("off");
  - the chord between two marks leaves the corridor by more than 0.12 ("cut");
  - the new head passes the last mark's stretch ("past").
  Each seam keeps the highest verified mark (`block.chain`).
- **Thaw assistance** (`Logic/ThawAssist`). `requiredPaths`, `pathComplexity` (Douglas–Peucker straightening, 0.4–1) and `initialProgress` (≤ 0.5 of the work) are Modifiers stats; `StatLogic.compute` clamps to the caps and floors. The server applies them at a reservation (`block.paths`), and the client applies the same from its Sync snapshot `trace` (re-synced through `traceSync`). Weak ice (`Trace.WEAK_ICE`) is built and off.

## Offline numbers (`lune run tools/sim/trace_sim.luau --blocks 20 --check`, 100 blocks, 30 s per scenario)

Progress = mean share of a block's work done; done = blocks completed; R14/time = class seconds ÷ time taken (1 = the R14 time).

| Scenario | Before (rev 24 rules, `--legacy`, 150 blocks) | Now (rev 66) |
|---|---|---|
| good (mouse) | — | 0.993, 100/100 done, R14/time 0.996 |
| touch (finger noise, touch corridor) | — | 0.993, 100/100, R14/time 0.986 |
| lowfps (12 fps) | — | 0.999, 100/100, R14/time 0.953 |
| lift (finger lifted 0.3 s every 0.8 s) | — | 0.995, 100/100 |
| leave (1.2 off the line for 0.4 s every 1 s) | — | 0.995, 100/100 |
| fast (one correct stroke at 6 u/s, no waiting) | — | 0.084, 0/100 |
| chaos (random strokes) | 0.741 | 0.404, 0/100 |
| maxtol (chaos, Beam 20 + Wide Beam corridor, plain heat rate) | 0.961 | 0.637, 1/100 |
| still | 0.078 | 0.000 |
| wiggle across the line | 0.048 | 0.000 |
| circle (r 0.3) | 0.149 | 0.142 (at most the stretch it sweeps), 0/100 |
| straight start→end stroke | 0.426 | 0.583, 5/100 (seams straighter than the corridor) |

Backwards and re-tracing are covered by `tests/TracePath.spec` ("backwards and re-tracing the finished part add nothing"), not by the sim.

- The "before" column only lists the abuse scenarios. The honest players are scripted for the rev 66 rules and the server model checks rev 66 marks, so their legacy runs are not a fair measure of the old game.
- With the honest players, the server model refused 0 reports.
- 192 of 307 seams bend no more than the corridor (0.35). On a block where every seam is that straight, a straight stroke along each seam is the trace.

## Residual risks

- About 5 % of blocks are traced by straight strokes (above). Making them bendier would change the layouts, which are frozen by R33 and the R14 work.
- Chaos over much longer than 30 s can trace a block by chance.
- **Faster heat completes more chaos** (rev 68 sim lines `wide`, `hotchaos`, `fastest`; not gated; DECISIONS rev 68). The trace may lead the heat by only 0.5, so the heat rate is what holds chaos back. In 30 s of chaos, 300 blocks:

  | Corridor | Heat | Blocks done |
  |---|---|---|
  | widest | plain rate | 10 |
  | widest | Wide Beam ×1.25 | 26 |
  | widest | Wide Beam ×1.4 | 32 |
  | plain | heater 30× the need | 28 |
  | widest | speed cap 40× | 102 |

  The 100-block `maxtol` gate (1 %) passes at 1/100, but it is 3.3 % at 300 blocks. The speed never widens the corridor. A trace-paced limit independent of the heat rate would close this; it is not built.
- Wide Beam's corridor gain shrinks as Beam Width grows (+43 % at Beam 0, +11 % at Beam 20): the pass gives the cap, Beam Width approaches it (DECISIONS rev 66, owner answer).
- Twin Beam's server-side spill is still not shown on the client until a re-sync (unchanged since rev 19).
- The sounds load and are measured in Studio (`docs/ASSET_LOG.md`), but nobody has listened to them yet: the owner's ear check is open.
- A lost unreliable report the 3 re-sent marks do not cover still ends in a "gap" refusal and a quiet re-sync (the traced front snaps back to the server's). It was not seen in any Studio run.
- The R27 zone tolerance factor (Birch 1.15 ... Sanctuary 0.92, §2 R27) is in the spec but not in `Config/Biomes` or the tracer, so every zone uses the plain corridor (Studio: 0.35 in Birch). This predates rev 66; implementing it is a separate change (the cap at 0.5 still holds).

## Studio checks (TRC-01-AC5, AC6)

`BeamQA` (client): `drive` takes a list of face points, one per frame (`false` lifts the beam; the second argument `true` uses the touch corridor); `driving` gives the frames left. `state` adds `corridor`, `pen`, `reach`, `melting`, `marker`, `fractures` and `samples`. The sounds' probe and report scripts are `art/audio/probe.lua` and `art/audio/report.lua` (roblox-sfx).

Results, 2026-12-04. The Play runs were on main c8eb6cb; the clips were re-recorded on b515da8. Heater 3. Most runs used QA blocks (`QA thawBlock`, placed on Birch ground); the rest used real Birch zone blocks. A closed-loop harness drove the beam through `BeamQA drive`. "Server" is `QA traceState`, which gives the refusals counted per player for TraceUpdate.

| Run | Block | Result | Server |
| --- | --- | --- | --- |
| perfect, mouse | small / medium | cracked in 3.07 s (corridor 0.35) | 0 refusals |
| slow, 0.4 x rate | medium | cracked in 6.10 s | 0 |
| fast hand, 4 x rate | medium | cracked in 2.49 s | 0 |
| touch | medium | cracked in 2.54 s (touch corridor 0.4375) | 0 |
| 12 fps (every 5th frame) | medium | cracked in 2.65 s | 0 |
| leave 1.5 s mid-seam, return | medium | head frozen (spread 0), marker shown, melting off; then cracked | 0 |
| finger lifted 0.6 s | medium | head frozen, focus kept; then cracked | 0 |
| exit mid-seam, re-enter | medium | client head after re-entry = head at exit (0.8416); cracked | 0 |
| chaos 10 s (5 u/s random walk) | medium | 45 % of the work, no crack; server heads = client heads | 0 |
| still 3 s on a seam start | large | 0 | 0 |
| jump to the end, held 2 s | large | 0.141 of 1.61 (the 0.2 s landing hold only) | 0 |
| backwards from 60 % | large | no gain (0.9599 before and after) | 0 |
| straight stroke, bend 0.41 > corridor | large | 0.96 to 1.24 of 1.60, no completion | 0 |
| straight stroke, bend 0.28 < corridor | large | 2.017 of 2.026: on this block every seam bends less than the corridor (the known 5 %, above) | - |
| forged reports (client FireServer) | large | heads unchanged, no toast | off 1, gap 1, past 2, args 2, speed 2 |
| real zone block | Birch medium | cracked in 2.57 s, the runner spawned, caught (pets 8 to 9) | 0 |
| 2 clients | Birch large + small | P2 cannot enter P1's block; P2's reports refused (reserved 2), heads unchanged; both trace at once and crack; P2 standing on P1's runner for 3 s gets nothing; P1 catches it (0 to 1) | 0 honest refusals |
| 20 enter/exit cycles | large | instances 24054 to 24054, sounds 12 to 12 (0 playing), emitters 18, beams 110, return markers 0, fractures 0, 0 enter failures | - |

Sounds in Play: the loudness envelopes are in `docs/ASSET_LOG.md`. The shatter starts at 0.1 s (`SoundBank.start`).

Visual review (opus/high subagent, recorded clips, PC 2000x1104 and Device Simulator iPhone 17 Pro 864x400, in `C:/Noctivane/Sandbox/trc01-qa/`). Round 1 passed the light-up, the return marker and the resume. It found no visible heat sparks on either device, and the crack hidden: the camera cut back to the pre-focus view and the QA reveal card covered the block. Fix 7fc7605: larger sparks that drift up, and the camera hands back facing the cracked block (Studio: look-direction dot 0.99999 on PC and phone, then the runner bolts).

Round 2 found more problems:
- The sparks were white specks.
- The block vanished with the camera cut.
- The return marker sat one segment ahead of the ember, so three similar balls showed.

Fix fb9cacb: warm sparks; the focus view holds 0.35 s on the burst while the controls come back at once; the marker sits at the glow's end (the heat front, inside the pick-up window) and replaces the ember.

Round 3 confirmed the marker and the hold. It also found that after the hand-back the pet bolted out behind the player's head (the default camera centres the character), and the sparks still looked cream on PC and borderline on phone.

Fix d3dfeb7: the handed-back view looks 25° beside the block; sparks at LightEmission 0.35, 60/s, holding their size longer. Measured on e8c5f78, per frame for 2.5 s after the hand-back: the runner is on screen in 132/132 frames and never behind the head, at least 159 px from it on PC (2006x1112) and 71 px on phone (750x382). The coordinator capped the visual review at three rounds, so this round was measured, not reviewed. Still open as visual debt: sparks borderline on phone (about 5 visible before d3dfeb7), and the crack is a moderate punch.

Final Studio suite on e8c5f78: 481 passed, 1 failed, 1 skipped. The failure is PetFollow.spec FOL-01-AC2, the followers work, not trace code. Ice02 subset: 7/0 in 5 of 5 runs. Before the d3dfeb7 fix, the Ice02 "forged or short marks" test failed about 1 run in 6. The cause was the test, not the server: a probe over 16 random blocks found 2 where the mark shifted two corridors sideways landed back on the bending seam, inside the window (an honest mark).

A suite run started while a measurement's pet runner was still out got 6 unrelated failures. The rerun with no runner out is the result above, so start runTests only with no runner of the player's out.

Best stills for the owner: `best-pc-3.png` (PC, 6.5 s) and `best-phone-3.png` (phone, 7.75 s); the best span is `pc-thaw-3.mp4` 2.5–9.1 s.

## Revision 69 (TRC-02): melt only under the beam (2026-12-04, committed)

Owner P0 (`design/owner-input/2026-12-04-thaw-p0.md`). Decision record: `design/DECISIONS.md` "spec
revision 69". Rules: GAME_SPEC R3, R4, R14, §3, §4 Thaw. Revisions 70 to 72 and 79 reached main first,
so `features.json` is 80. The rev 66 model above (fronts, corridor, trace marks) is gone. The earlier
passage-check experiment (CONFIRM, ALIGN_*) was dropped: it cost honest traces 40-55 % and still missed
the chaos gate.

### Why rev 66 failed the owner
- The heat front ran along the line at the heater's rate behind the traced front, within a corridor of
  0.35-0.5 units (15-40 px). A cursor parked ahead of the heat kept the line thawing by itself.
- The server checked mark geometry, not dwell (Codex audit A1).

### Model
- Melt samples every 0.08 units. The beam's spot (0.12 units of arc around its nearest point on the
  touched line) melts by dt / seconds per spot. Nothing else melts; gaps stay open.
- Contact: the drawn half-thickness + 2 px x the zone factor (R27). Lines are drawn at least 8 px.
  Thickness grows with width (0.07-0.26 units, log scale). The server clamps the reported contact to
  the widest honest one (25 px per unit, + 0.02).
- Warm-up: 0.2 s on one line before melting. A turn onto a line that meets the current one keeps it.
  A lift resets it. At a junction the open line wins. Twin Beam melts the same share of the next open
  line.
- Width: the dwell budget (base time less the line moves, at least half the base) x 2 SPOT / total
  line length x the lineWidth stat. Seconds per spot = width / melt speed, floored so the whole block
  takes at least 0.6 s.
- Layers on the trace face; a closed layer bursts and the next appears on the same face.
- Trace face: `FocusFrame.pickFace`; hysteresis FACE_KEEP 0.2; the server takes faces within FACE_SLACK
  0.45 of the best, stores it per reservation, refuses others (`face`); FACE_BEHIND 2 studs.
- Server: replays the samples (`TraceLogic.replay`) within a bank of real time (at most 1 s, unused
  time expires). Reliable TraceUpdate at 10 Hz, up to 24 samples each. `traceSync` when the shares
  differ by more than 1 %. Counters `scaled` and `drift` go to QA `traceState`.

### White piece on closed lines (owner image)
- Cause: four rev 66 leftovers. The finished-seam tint (CRACK_ACTIVE), round end tips, permanent warm
  neon overlays on finished seams, and a refused report's reset, which re-lit the head.
- Now: per sample a dark rim and a pale core. A sample narrows and fades as it melts; a closed sample
  is a faint thin scar. The ember, sparks and sizzle show only while melting. BeamQA `paint` reports
  the cores still shown per line.

### Twice the lines: every case (`lune run tools/sim/trace_sim.luau --layouts`, 200 seeds per cell)

Count = (class range + rarity extras + zone extras) x 2. Two rules could undo the doubling; both are
handled so they never remove a line:
- Minimum seam length: 1.5 units (rev 33) would cap most doubled layouts at their old count. Now
  MIN_SEAM 1.0, and a seam shorter after the split is lifted to 1.0 (the total line grows). The
  "lifted" column below is the share of seams that needed this.
- Face size: one face holds at most 8 seams and 9 units of line. More goes onto another layer (at
  most 6); the "extra layers" column is the share of blocks that got layers beyond their rarity's
  (Common-Epic 1, Legendary-Mythic 2, Celestial+ 3).

Birch (zone extras 0):

| Rarity | Class | Rev 68 | Rev 69 | Layers | Lifted | Extra layers |
|---|---|---|---|---|---|---|
| Common | Small / Medium | 1-2 / 2 | 2-4 / 4-6 | 1 / 1 | 0 / 19 % | 0 / 0 % |
| Uncommon | Small / Medium / Large | 1-2 / 2 / 2 | 2-4 / 4-6 / 6-8 | 1 | 0 / 6 / 39 % | 0 % |
| Rare | Small / Medium / Large / Titan | 1-2 / 2-3 / 3 / 3 | 2-4 / 4-6 / 6-8 / 8-10 | 2 | 0 / 0 / 6 / 36 % | 100 % |
| Epic | Medium / Large / Titan / Core | 2-3 / 3 / 3 / 3 | 6-8 / 8-10 / 10-12 / 12-14 | 2 | 0 / 14 / 46 / 85 % | 100 % |
| Legendary | Large / Titan / Core | 3-4 / 4 / 4 | 8-10 / 10-12 / 12-14 | 2-3 | 0 / 9 / 32 % | 30 / 6 / 5 % |
| Mythic | Large / Titan / Core | 3-4 / 4-5 / 5 | 8-10 / 10-12 / 12-14 | 2-4 | 0 / 0 / 13 % | 100 / 96 / 96 % |
| Celestial | Titan / Core | 4-5 / 5-6 | 12-14 / 14-16 | 3-4 | 0 / 8 % | 4 / 13 % |
| Transcendent | Titan / Core | 4-5 / 5-6 | 12-14 / 14-16 | 3-5 | 0 / 1 % | 77 / 84 % |
| Divine | Core | 5-6 | 14-16 | 4-5 | 0 % | 100 % |

Sanctuary (zone extras 2): every cell has 4 more seams than Birch (Common Small 6-8 up to Divine Core
18-20). More seams are lifted (up to 100 % on Common Medium, Rare Titan and Epic Titan/Core), and
Medium and larger blocks get extra layers more often. Full table:
`C:/Noctivane/Sandbox/thaw-a-pet/rev69/layouts.log`.

Phone floor (`tests/FocusFrame.spec`, 706 x 388 view, every class and both face orientations):
- MIN_SEAM_PX 20.
- Broad faces give the shortest seam about 29.3 px.
- Narrow side faces are framed by height. Measured: Polar Small 21.0 px, Coral Large 23.1, Coral Core
  25.0, Coral Titan 25.9, Polar Medium 26.0.
- Open option: a per-face layout in screen units, so a narrow side face draws its seams in its own
  proportions.

### Gates (`lune run tools/sim/trace_sim.luau --check`, 300 blocks per cell)

| Level | Mouse / touch / 12 fps / lift | Chaos 30 s | Beside 5 / 10 px | Ahead | Offset 5 / 10 / 20 / 40 px |
|---|---|---|---|---|---|
| plain (speed 1, width 1) | 100 % melted out (medians 5.2 / 5.3 / 7.0 / 10.9 s) | 0.0 % (mean melted 39 %) | 0 melted | 0 beyond the spot | 0.0 % (mean 2.1 / 0.6 / 0.2 / 0.2 %) |
| boosts (speed 4, width 0.397) | 100 % | 0.0 % (46 %) | 0 | 0 | 0.0 % (3.6 / 0.7 / 0.0 / 0.2 %) |
| cap (speed 40, width 0.278) | 100 % | 0.0 % (51 %) | 0 | 0 | 0.0 % (3.4 / 0.8 / 0.1 / 0.1 %) |

- Chaos runs at the server's widest contact. Seeds 1-3 all give 0.0 % (with WARMUP 0.12: 0.0, 1.0
  and 1.0 %).
- Chaos still melts a share of each block's samples (strokes that happen to run along a line for
  0.2 s), but it completes none.
- Log: `C:/Noctivane/Sandbox/thaw-a-pet/rev69/trace_sim_check.log`.

### Times (Sanctuary, top heater, Beam 20, mouse; median s, with the synergy kit / without)

| Rarity | Times |
|---|---|
| Common | 3.2-4.3 |
| Epic | Core 15.0 / 16.9 (Medium 6.3, Large 9.4, Titan 11.3 with the kit) |
| Legendary | Core 18.7 / 22.6 |
| Mythic | Core 25.1 / 30.5 |
| Celestial | Core 31.9 / 39.8 |
| Transcendent | Core 37.1 / 47.1 |
| Divine | Core 45.1 / 58.3 |

Owner targets: Common a few s, Epic <= ~15 s, top ~45 s. The rarity factors were tuned once to the
closest fit; DECISIONS shows the first set and its times.

### Economy (`node tools/sim/economy_sim.mjs --check`)
- PASSED; `docs/ECONOMY_SIM.md` regenerated. Moved against the parent commit:
  - Zone 2: 6.0 to 5.9 min.
  - Zone 8: 8.18 to 8.19 h.
  - First Legendary: 3.85 to 3.94 h median.
- Every target is still met.

### Tests (offline, Lune)
- 21 thaw-related specs pass:
  - TracePath 13, Seams 4 (+1 engine skip), Thaw 3 (+1), Beam 6, FocusFrame 7, Upgrades 10.
  - Ice02 2 (+5 engine skips), Arc01 7 (1 offline failure, the same on the base).
- The whole offline suite, merged with main 0b58faa: 431 passed, 18 failed, 73 skipped (main alone: 430,
  19, 70). The 18 failures are the same specs failing on main (engine services not emulated offline);
  only the thaw specs differ.
- `node tools/rbx-check.mjs`: PASS.

### Studio checklist (next phase; no Studio tool was used for rev 69 yet)
1. `runTests` in Studio for TracePath, Seams, Thaw, Ice02, Beam, FocusFrame, Arc01, Upgrades,
   CatchEngine, Spark (engine parts: client equals server, forged face, bank, sight at reservation, A6
   retry, a bound crack marks the prize paid).
2. Real mouse: hold the cursor 5, 10, 20 and 40 px beside a line (`probe`: offLineMelt 0); hold still
   on a line (only its spot closes); hold still beside it; an honest trace cracks the block with no
   `scaled` and little `drift` in QA `traceState`.
3. Approach a block from all four sides and from a corner: the camera frames the nearest side face, the
   server's `TraceFace` matches, and a corner keeps the face. Fire TraceBegin with another face: it is
   refused with `face`.
4. A layered block (Legendary or rarer): each layer bursts and the next appears on the same face.
5. Closed lines: hover and hold. BeamQA `paint` shows 0 cores on closed lines; no glow, sparks or ember.
6. Phone (Device Simulator, landscape): lines at least 8 px, the shortest seam at least 20 px, touch
   traces crack the block; the finger that opened focus steers.
7. Visual verdicts by an opus/high visual-review subagent (desktop and phone): thickness reads as
   width; melted parts narrow and fade and gaps stay visible; nothing glows on closed lines; the ember
   shows only while melting.

## Codex thaw audit and owner reports (2026-12-04, owner away)

Review with the evidence: `docs/reviews/2026-12-04-codex-thaw-audit.md`.

- Warm-up gathered, not unbroken: WARMUP 0.4 s of contact on a line (WARM_HOLD 0.1 kept above it),
  draining at WARM_DRAIN 1.5 s/s off every line, kept across lifts and landings; moving onto another
  line restarts it unless the lines meet there. The contact held during it (`Line.pend`) melts once
  the line is warm. Re-syncs carry it (`TraceLogic.syncPayload`).
- The melted share is exactly 1 when complete and below 1 before: the share summed to
  1.0000000000000007 on multi-layer blocks, so the server refused the last report and every
  keep-alive and the reservation timed out (the owner's "layer 2 ... thrown out").
- The power-ratio ease neither removes nor pre-melts lines; it is dwell only:
  seconds per spot x (1 - EASE_DWELL e)(1 - EASE_LENGTH e).
- Off-face beam points lift the beam (`TraceLogic.onFace`); the beam never starts in the ice: the
  stance clears the face by NOZZLE_CLEAR 1.5 (side choice, then a turn of at most 10 degrees, FRONT
  1.9), the live Tip is re-checked after the turn (LIVE_CLEAR 1.2, then a turn with the measured
  nozzle, then a step back), no beam under TIP_MIN 0.1.
- Dwell cue: a 44 x 7 px bar over the contact, filled by `TraceLogic.spotShare`; a faint ember while
  warming; three sparks when part of a line opens under the beam.

### Gates (`trace_sim --check`, 300 blocks per cell; plain level)

| Player | e3d1173 | Now |
|---|---|---|
| mouse / touch / 12 fps / lift (median s) | 5.2 / 5.3 / 7.0 / 11.1 | 5.2 / 3.8 / 6.8 / 8.4 |
| wobble (6 px jitter, new) | 31 s median | 9.0 s |
| swipe 400 px/s / flick with lifts (new) | 24 % / 17 % melted out | 100 % / 100 % |
| chaos 30 s melts out | 0.0 % | 0.3 % (seeds 1-3, every level: at most 0.7 %) |
| beside, ahead, offset | pass | pass |
| flow: rarity x class, client + server (new) | 113 / 288 cracked, 175 timeouts | 432 / 432, none |

Times (top heater, Beam 20, median s, kit / without): Common 4.9-6.5 (was 3.2-4.3: every line now
stays), Epic core 15.6 / 17.0, Divine core 41.9 / 54.1; `--check` gates the Divine core with the kit at
45 s +- 15 % (Codex full audit row 15). Log:
`C:/Noctivane/Sandbox/thaw-a-pet/codex-thaw-audit/v3-trace_sim.log`.

Offline specs (all 84, Lune): 511 passed, 19 failed, 82 skipped. The 19 fail on e3d1173 as well: 15
need the engine (a service Lune does not emulate), Heaters.spec x3 (Lune DOM properties) and Qlt03
AC2. Thaw.spec R14 (the "beside" fixture) and Arc01 AC1 (Field Notes) are engine tests: run them in
Studio.

## Studio full-matrix QA fixes (2026-12-05)

Review with the evidence and the Studio checklist: `docs/reviews/2026-12-05-thaw-qa-fixes.md`.

- Line ends: the spot's window is cut off at a line's ends, so a steady pass gave the end samples about
  two thirds of the middle's contact (Legendary/Divine stopped at 0.96-0.99). `TraceLogic.endBoost`
  evens it (1 in the middle, at most 2 at an end), and a swept step now shares its time over the
  stretch it covers (a sample was counted wholly in or out at the step's midpoint: 0.87-1.17 x the
  designed contact). trace_sim `steady` gates it: one pass at 0.9 x the closing pace opens every
  Legendary-Divine line, and at every rarity every pass that lasts the warm-up opens its line.
- Warm-up breaks clear only the layer holding contact (`heldLayer`; Codex verification audit N5).
- Dwell cue: a ScreenGui frame placed from the contact's viewport point (`Logic/DwellCue`), not an
  AlwaysOnTop billboard (never in captures).
- The nozzle is kept LIVE_CLEAR out through the whole trace (`FocusFrame.keep`), and the heater and
  arm fade while they cover the traced line (`FocusFrame.covers`).

## TRC-02 Studio gate fixes (2026-12-05)

Review with the numbers and the Studio checklist: `docs/reviews/2026-12-05-trc02-gate-fixes.md`.

- Finish rule (D6, one 1.0 x pass left dashed remnants): while the beam is warm on a line, the line
  closes as a whole once its melted share is >= FINISH_SHARE 0.9, no sample is under FINISH_MIN 0.7
  and every sample under the spot is >= FINISH_SPOT 0.9 (`TraceLogic.finish`, run by client and
  server in `sample`). trace_sim `pass` models a real hand (TraceHand.pass): mouse at 1.0 x opens
  2.2 % -> 95.6 % of lines (+2.9 % need only a hold under the last spot), no line is left with only
  slivers, and 1.2 x keeps its gaps (1.7 % mouse, 0.1 % touch). "Too fast" is now 1.2 x: a steady
  1.1 x pass (0.91 everywhere) finishes. Divine core with the kit 39.1 -> 39.0 s.
- Line floor (P1): each drawn sample is at least MIN_PX across where it is on the focus camera
  (`FocusFrame.acrossPx`); the contact counts with the thinnest line (`FocusFrame.thinPx`).
- Billboards over the face hide (BandClear) and world props on a sight line fade (FocusClear) (P2, P3).
- No hit glow on a closed line (`TraceLogic.onClosed`, D7).

## Round 4: Studio gate fixes (2026-12-05)

Review with the numbers and the Studio checklist: `docs/reviews/2026-12-05-thaw-round4.md`.

- Burst grace: after a layer bursts nothing melts for `Trace.BURST_GRACE` 0.5 s of beam time, then the
  usual fresh warm-up; a lift ends the grace. A drag carried over the burst no longer melts the next
  layer (the gate's Divine layer 2 line 1 at 0.568). trace_sim flow adds a `carry` player and gates a
  new layer's first 0.9 s at 0 melt (0.000 over 760 new layers).
- Finish on leaving: the finish rule also runs when the beam leaves a warm line or lifts off it
  (`TraceLogic.leave`, `lift`). Lifts are samples (`Trace.LIFT` = -2) so the server replays them; the
  client emits the stroke up to the release point first. Samples within a spot of a line's ends count
  in the share only (`TraceLogic.finishable`). FINISH_SHARE 0.82, FINISH_MIN 0.6, FINISH_SPOT 0.9:
  "too fast" is about 1.35 x (was 1.2 x). TraceHand.pass calibrated to the gate (per-line pace spread,
  early release): mouse at 1.0 x opens 98.7 % (was 16.0 % on that hand), 1.35 x 1.2 %; Divine kit
  40.4 s.
- Touch: the finger offset fades to 0 over the bottom 140 px (`BeamLogic.fingerAim`), and touch
  positions get the GUI inset added (viewport rays).
- Line width: each sample is drawn no wider on screen than the line at the face centre
  (`FocusFrame.drawUnits`); Core near sides were up to 25 % fatter.
- Not fixed: the character over the face on the sanctum terraces (not reproduced by the framing
  model; Studio measurement first).

## Round 5: Studio gate and Codex audit fixes (2026-12-05)

Review with the evidence and the Studio checklist: `docs/reviews/2026-12-05-thaw-round5.md`.

- Focus camera vs the world: `FocusFrame.unblocked` raises the camera (5 degree steps, 10 to 35
  degrees down) over the world's solids while that hides less of the face; what still hides it fades
  in FocusClear at any size (the 24-stud limit is gone). Sanctum terraces no longer hide the face.
- Character over the face: its parts (not the held heater and arm) fade to 0.7 while over the face's
  grid or a drawn line (`FocusFrame.covering`).
- Stroke logic in `BeamLogic.strokeFrame` / `endStroke`: a release and a re-press in one frame lift the
  old stroke first; an explicit Exit sends the closing stroke and the queue (at most 2 reports) before
  TraceEnd.
- Dwell bar in one coordinate space (`DwellCue.placeIn`); FocusClear re-queries props every 0.5 s.

## Rev 161: crack shapes and side cracks (2026-12-09, offline)

Owner: "Cracks need different shapes: circles, squares, ovals, little stars. Either big ones or a bunch of
small ones. And the lines we have now." and "little cracks spread out sideways ... That existed before".
Decisions and evidence: `design/DECISIONS.md` "spec revision 161"; plan TRC-05.

- Modules: `Logic/SeamShapes` (outlines without trig, the set and kind rolls, placement in boxes in the zone
  metric, `fit` per face), `Logic/SideCracks` (pure side-crack layout and look), closure-aware `SeamGeom`
  (`closed`, audit, `pieces`) and `TraceLogic` (`range` / `wrap` across the join), `IceLogic.layout` (the roll on
  `shapeSeed`'s stream, `fit` in `thaw`), `SeamLayout.place` `fixed` boxes (count overrides),
  BeamController (side-crack parts per layer).
- The rev 66 fractures above (`state.fractures`, the 20-cycle table) went with the heat front in rev 69
  (e748b97). Their replacement is in BeamQA `paint`: per line `shape` (closed), `side` (cracks built) and
  `sideShown` (drawn now).
- Tools: `lune run tools/sim/trace_sim.luau --only shapes` forces every layer to one set and kind (lines,
  big circle / oval / square / star, cluster circle / oval / square) and gates the active hand at ICE-07's
  +- 15 % of the class time; `--styles` counts shape kinds per zone. `SeamShapes.force.regime` / `.kind` force
  a set in specs and sims (never set in game code).
- Offline render (not committed): an SVG contact sheet of every zone's layer 1 with side cracks drawn grown;
  an opus visual review found every kind recognisable, big and cluster sets distinct and no side crack off the
  face or across a seam; its "a face-filling square reads as a frame" led to SHAPE_FILL 0.8.
- Deferred to the Studio batch (TRC-05-AC8): every kind in both sets at player pace with a mouse (no stuck
  sample at the join), the overheat with the beam inside and outside a shape, a Coral shell stage, Core Ice with
  shapes, side cracks on Normal, Low effects and Reduced Motion, and phone readability (desktop first).

Rev 161c (2026-12-09, Studio): the side cracks were invisible at play distance (dark hairlines that faded to
0.78 see-through once their sample closed). Now a pale unlit core over a darker edge, 0.45 x the line wide
(at least 4.4 px, at most half a line), tapered, 0.26-0.4 units at 50-78 degrees, staying (0.2 see-through) on
the closed line; `SideCracks.width` / `edge`, Config/Trace SIDE_WIDTH .. SIDE_EDGE. DECISIONS "161c".

Rev 161d (2026-12-09, owner "давай"): clusters of small stars.
- STAR_GAP 0.27 applies only inside one star. It is above DRAWN_MAX, so a beam on one arm melts that arm
  only.
- Small stars are STAR_SMALL 0.23-0.28 with inner corners at 0.6-0.64; cluster kind weight 3.
- `SeamGeom.audit` takes a self gap per seam (`SeamShapes.selfGaps`).
- `trace_sim --only shapes` gains a cluster:star variant, gated at ± 15 % and a slip ratio of at most 1.5.
  `--styles` prints the kind shares per set.
- FocusFrame.spec gates the smallest shape extent at 20 px on a phone.

Rev 161e (2026-12-09, owner): side cracks are drawn like the cleared seam and spread to both sides, and the
camera shake is back.
- Side cracks:
  - one CRACK_RIM part per piece, Trace.SCAR_WIDTH of the line, `SideCracks.rimAlpha`, shared with paintLine;
  - both sides of an open line, with FLIP and at most two drawn in a row on one side;
  - INWARD on shapes other than stars;
  - the own-line crossing test skips ROOT_SKIP at the root. Float noise there had pushed cracks to one side.
- Camera shake:
  - rev 24-124's ShakeLogic shake is back while the beam is on the block;
  - `ShakeLogic.wanted` turns it off with the setting or Reduced Motion;
  - the pointer ray and the gamepad cursor aim through `aimView` (camBase * shakeOff, the view as drawn).

Rev 161f (2026-12-09, owner: "slightly unusual shapes"): seeded irregular outlines in `SeamShapes.unit`.
- Circles and ovals get SHAPE_WOBBLE harmonics. Squares get SQUARE_SKEW and SQUARE_SOFT; stars get
  STAR_TIP_VAR, STAR_TIP_TURN and STAR_INNER_VAR.
- Placed shapes are checked by `SeamShapes.settle` with `SeamGeom.outlineOk`: redrawn at half
  irregularity, then plain, inside the box or where there is room.
- DECISIONS "161d", "161e" and "161f".

Rev 161h (2026-12-09, owner in Studio: side cracks "appear with a delay of half a second to one second";
"they should look like the big cleared crack in colour"):
- Cause: not the melt or the paint (both on the frame the beam passes), but the crack's growth: 0 of it on
  that frame, then linear over 0.3 s at the scar's 0.8 see-through.
- `SideCracks.frame`: START 0.5 of the crack on the paint its sample reaches SHOW, full after GROW 0.08 s;
  `atOnce` (first paint, Low effects) and Reduced Motion full at once; hidden with its clock cleared under
  SHOW (a traceSync rollback). `paintLine` steps the cracks of the samples it repaints (`stepSide`), so
  rebuild frames no longer blink them; a burst paints the old layer `final` before it dissolves.
- One part for the seam rim and the cracks (`SideCracks.RIM_PART`); the crack takes the cleared seam's
  width and transparency at every stage (`SideCracks.cleared`); the seam's look per sample is
  `SideCracks.sampleLook`.
- DECISIONS "161h".
