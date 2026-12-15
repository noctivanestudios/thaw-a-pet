# Codex thaw audit and owner thaw reports — 2026-12-04

Scope: Codex's five thaw findings (#1-#5), the Studio QA follow-ups (coordinator items Q1-Q4), the
owner's live-play reports (O1-O5) and Codex full audit row 15. Branch
`worktree-agent-a1a1d8c73632629d9` off e3d1173. Owner away: every call below was made without asking
and is reversible (`design/DECISIONS.md`, same date). Each finding was reproduced on e3d1173 before the
fix (a failing spec or sim gate), then fixed; the same check passes after.

Evidence on e3d1173 vs this branch (the new specs and sim scenarios run against the old `src`):

| Check | e3d1173 | Branch |
|---|---|---|
| 57 px seam (shortest on a 667x375 phone, QA), 40 lifted flicks at 200 / 300 / 400 px/s | 0.000 melted | melted out in 4 / 5 / 8 passes |
| trace_sim swipe (mouse, 400 px/s) / flick (touch, lifts) melt out in 300 s | 24 % / 17 % | 100 % / 100 % |
| trace_sim wobble (6 px jitter) median | 31 s | 9.0 s |
| Closed 1.01 line, melted share | 1.0000000000000002 (server refuses "args") | 1 |
| Multi-layer block traced out (TracePath P0 spec) | 1.0000000000000007 | 1 |
| Re-sync 50 ms before the warm-up ends: server / client share 30 frames later | 0.2982 / 0.2149 | 0.3289 / 0.3289 |
| Tier 12 heater, 40 Uncommon Small Birch blocks traced with fewer seams than generated | 40 | 0 |
| End-to-end flow, 288 runs (below) | 113 crack, 175 timeouts, 1664 refused reports, 180 layers part-melted | 288 crack, 0, 0, 0 |
| New specs on e3d1173 (TracePath + FocusFrame) | 8 fail | pass |

## Findings

| # | Sev | Finding | Verdict | Fix | Test |
|---|---|---|---|---|---|
| #1 | P0 | 300 ms unbroken warm-up: a correct swipe over a short seam melts nothing | **Confirmed** (above; the shortest seams and fast swipes, as QA predicted) | Gathered warm-up (`TraceLogic`): contact on a line gathers up to WARMUP 0.4 + WARM_HOLD 0.1 s, drains at WARM_DRAIN 1.5 s/s off every line, is kept across lifts and landings, carried where two lines meet; the contact held during the warm-up (`Line.pend`, per sample) melts once the line is warm. Chaos protections kept: chaos 30 s melts out <= 0.7 % (seeds 1-3, every level) | TracePath "audit #1" (57 px flicks, overshooting mouse, single pass and crossings melt 0), trace_sim swipe/flick/wobble gates |
| #2 | P1 | A point past MAX_COORD makes the server refuse the whole report | **Confirmed** (`samplesOk` false on a sweep from u 2.9) | `TraceLogic.onFace`; BeamController lifts the beam off the face | TracePath "audit #2" |
| #3 | P1 | Melted share > 1 stalls the crack | **Confirmed**: 1177 of 3001 single lines summed over 1; the last report and every keep-alive were refused, nothing renewed the reservation | `progress` is exactly 1 when complete, else at most 1 - 1e-9 | TracePath "audit #3", "owner P0" |
| #4 | P1 | Re-sync drops the warm-up credit | **Confirmed** (`sendSync` sent no warm-up) | `TraceLogic.syncPayload` (the whole snapshot with `pend`); `restore` validates it | TracePath "audit #4" |
| #5 | P2 | A blocked approach puts the beam inside the ice | **Confirmed by code** (aim used the planned nozzle only) | `FocusFrame.tipOut/reachOf/TIP_MIN/LIVE_CLEAR`; after the turn BeamController measures the live Tip: under 1.2 studs it turns with the measured nozzle, then steps back; no beam while the Tip is < 0.1 out | FocusFrame "audit #5"; Studio check below |

## Coordinator items (Studio QA on main)

| # | Item | Verdict | Fix | Test |
|---|---|---|---|---|
| Q1 | Power-ratio ease cut a tier 12 Uncommon Small from 4 seams to 1 | **Confirmed** (40/40 blocks) | `ThawAssist.apply` keeps every layer and seam; the speed-up is dwell (`EASE_DWELL` 0.85) | TracePath ThawAssist test (40 seeds) |
| Q2 | Thaw.spec "beside" flake (~6/16) | **Confirmed by fixture**: the point beside line 1's middle could lie on its bend or another line | `TraceHand.beside`: a point 2 x contact beside a line, checked >= that far from every line of the active layer on the block's face | Thaw.spec (engine; offline it skips) |
| Q3 | Arc01 AC1 expects 42533, gets +30/+60 | **Confirmed**: Field Notes pay on the catch (R28, Milestone) | The expectation adds the notes paid during the crack (`Notes.paid` before/after, `NoteLogic.reward`) | Arc01 AC1 (engine; not run here) |
| Q4 | Narrow face scores higher for the next broad face (1.96 vs 1.58) | **Open**: `faceScores` divides by each half depth, so a spot 1.8 studs off a narrow face scores high for its neighbour; changing it moves corner picks and the server's `faceAllowed` slack | Not changed (no cheap, clearly safe fix) | — |

## Owner reports (live play)

| # | Report | Cause | Fix | Test |
|---|---|---|---|---|
| O1 | "after tracing every line of layer 2 nothing happens; ~5 s later I am thrown out" (layer 1 too) | #3: the finished share 1.0000000000000007, the last report and keep-alives refused "args", the reservation timed out (RESERVE_TIMEOUT 8 s) | #3 | trace_sim flow gates, TracePath P0 |
| O2 | "the character a bit further"; the muzzle into a Medium face | Nozzle clearance 0.4 (QA min 0.447 at tier 12) | NOZZLE_CLEAR 1.5: the side with more clearance, then a turn of at most 10 degrees; FRONT 1.8 -> 1.9 (2.0, or SIDE 2.95, fails the framing specs: yaw > 20 degrees or the character past CHAR_MAX); live re-check (#5) | FocusFrame nozzle test (13 heaters, every size, yaw, face, 12 approaches) |
| O3 | Holding a spot is not intuitive; wants a small progress cue | No cue during the warm-up or the hold | One BillboardGui bar (44 x 7 px, no text) over the contact, filled by `TraceLogic.spotShare` (melt + warm-up contact of the spot); a faint still ember while warming; 3 sparks when part of a line opens | TracePath "lines start whole ... dwell cue fills"; Studio check below |
| O4 | "some lines appear already half-thawed" | The power-ratio ease melted EASE_INITIAL 0.5 x e of every line of every layer before the first touch | No head start; the time moves into dwell: seconds per spot x (1 - 0.85 e)(1 - 0.5 e) | TracePath (every layer starts whole at 3 heat levels), flow gate "every line starts whole" |
| O5 | "I cannot thaw Rare and above to the end" | O1 (multi-layer blocks hit it every time the last layer closed; single layers too) | #3 | flow matrix below |

### End-to-end flow matrix (`trace_sim --only flow --blocks 100`; cracked / runs, mouse + touch + swipe, P = 1 and 200)

| Rarity | e3d1173 | Branch |
|---|---|---|
| Common | Small 3/12, Medium 4/12 | 12/12, 12/12 |
| Uncommon | Small 9/12, Medium 3/12, Large 2/12 | all 12/12 |
| Rare | Small 9, Medium 2, Large 8, Titan 6 /12 | all 12/12 |
| Epic | Medium 5, Large 4, Titan 2, Core 4 /12 | all 12/12 |
| Legendary | Large 6, Titan 6, Core 2 /12 | all 12/12 |
| Mythic | Large 2, Titan 5, Core 6 /12 | all 12/12 |
| Celestial | Titan 6, Core 7 /12 | all 12/12 |
| Transcendent | Titan 2, Core 4 /12 | all 12/12 |
| Divine | Core 6/12 | 12/12 |

Every failure on e3d1173 was a reservation timeout after refused reports; every block had its lines
part-melted at P = 200. On the branch every layer bursts on the server, no report is refused, no
timeout. `--check` gates it (300 blocks: 432/432).

## Codex full audit row 15 (Divine Core time)

The ~45 s target is the fully kitted top player (TRACE-REWORK times table: with the synergy kit /
without). Re-measured: with the kit 41.3 s (e3d1173) -> 41.9 s (branch), p90 42.3; without 54.2 -> 54.1.
On target: no tuning. `trace_sim --check` now gates that median at 45 s +- 15 %.

## Other defects seen in the flow

- An off-face drag refused whole reports and so let the reservation time out (also #2).
- Not changed, listed: the stat InitialProgress (0-0.5 of every line melted at the start) still exists
  for future gear; nothing sets it, and it would bring O4 back. `adopt` rebuilds the layer's parts on
  every re-sync (cost, not a defect). If a prop blocks the step back (#5), the beam stays off until the
  player exits and re-enters.

## Gates

trace_sim `--check`: PASS (log `C:/Noctivane/Sandbox/thaw-a-pet/codex-thaw-audit/v3-trace_sim.log`).
economy_sim `--check`: PASS. rbx-check: PASS. Offline specs (84): 511 passed, 19 failed, 82 skipped;
the 19 fail on e3d1173 too (15 engine-only, Heaters.spec x3 Lune DOM, Qlt03 AC2), none new. Thaw.spec
R14 and Arc01 AC1 are engine tests (Studio).

## Studio checklist (next QA pass; mouse and a phone in the Device Simulator)

1. Shortest seam on a phone: flick it with lifts; it melts within a few passes; the bar fills.
2. Mouse swipe back and forth over a Small block's lines at a normal pace: they melt.
3. Rare+ block (2-5 layers): every layer bursts, the block cracks; no exit from focus.
4. Strong heater on zone 1 ice: no line appears part-melted; seam count as generated.
5. Hold on a wide line: the bar over the contact fills, sparks pop as parts open; no text.
6. Tier 12 on a Small narrow face and a Medium face, both sides: `traceState` nozzleOut >= 1.2,
   `stance` 3; the muzzle clearly in front of the ice.
7. Drag the beam off the face edge and back: it lifts and lands again, no "args" in `traceRejects`.
8. Block the walk with a prop: the character turns or steps back; no beam from inside the ice.
